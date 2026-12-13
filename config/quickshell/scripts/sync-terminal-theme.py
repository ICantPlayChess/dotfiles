#!/usr/bin/env python3
"""Sync active Sunflower theme colors to Fastfetch and plain Neovim."""

from __future__ import annotations

import colorsys
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import zlib
from pathlib import Path

HOME = Path.home()
SUNFLOWER_DIR = HOME / ".config" / "sunflower"
THEMES_DIR = SUNFLOWER_DIR / "themes"
ACTIVE_THEME_FILE = SUNFLOWER_DIR / "active-theme"
DEFAULT_THEME_FILE = SUNFLOWER_DIR / "default-theme"

FASTFETCH_CONFIG = HOME / ".config" / "fastfetch" / "config.jsonc"
NVIM_THEME_LUA = HOME / ".config" / "nvim" / "lua" / "theme_sync.lua"
EWW_THEME_SCSS = HOME / ".config" / "eww" / "theme.scss"
CAVA_CONFIG = HOME / ".config" / "cava" / "config"
WAL_COLORS_JSON = HOME / ".cache" / "wal" / "colors.json"
WALLPAPER_STATE = HOME / ".cache" / "sunflower" / "current-wallpaper"
HYPR_THEME_LUA = HOME / ".config" / "hypr" / "config" / "theme-colors.lua"
HYPR_THEME_CONF = HOME / ".config" / "hypr" / "config" / "theme-colors.conf"
WLOGOUT_DIR = HOME / ".config" / "wlogout"
WLOGOUT_STYLE_CSS = WLOGOUT_DIR / "style.css"
WLOGOUT_ICONS_DIR = WLOGOUT_DIR / "icons"
WLOGOUT_GRAIN_SVG = WLOGOUT_DIR / "grain.svg"


def strip_jsonc_comments(raw: str) -> str:
    """Remove // and /* */ comments and trailing commas outside JSON string literals."""
    pattern = re.compile(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*[\s\S]*?\*/')
    no_comments = pattern.sub(lambda m: m.group(1) if m.group(1) else "", raw)
    return re.sub(r",(\s*[}\]])", r"\1", no_comments)


def resolve_theme_id(arg_theme: str | None) -> str:
    if arg_theme and arg_theme.strip():
        return arg_theme.strip()
    for path in (ACTIVE_THEME_FILE, DEFAULT_THEME_FILE):
        if path.is_file():
            val = path.read_text(encoding="utf-8").strip()
            if val:
                return val
    return "sunflower"


def load_theme(theme_id: str) -> dict:
    theme_path = THEMES_DIR / f"{theme_id}.json"
    if not theme_path.is_file():
        raise FileNotFoundError(f"Theme JSON not found: {theme_path}")
    return json.loads(theme_path.read_text(encoding="utf-8"))


DEFAULT_FASTFETCH_MODULES = [
    "title",
    "separator",
    "os",
    "host",
    "kernel",
    "uptime",
    "packages",
    "shell",
    "wm",
    "terminal",
    "cpu",
    "gpu",
    "memory",
    "disk",
    "break",
    "colors",
]


IMAGE_LOGO_TYPES = {"kitty", "kitty-direct", "sixel", "iterm", "chafa"}


def _render_cat_halfblocks(logo_png: Path, out_txt: Path, colors: dict) -> bool:
    try:
        from PIL import Image
    except ImportError:
        return False

    if not logo_png.is_file():
        return False

    primary_rgb = _hex_to_rgb(colors.get("accent", "#5b8def"))
    secondary_rgb = _hex_to_rgb(colors.get("accentActive") or colors.get("accentHover") or colors.get("info") or "#818cf8")
    mid_rgb = _hex_to_rgb(colors.get("textSecondary") or colors.get("textMuted") or "#b8c4d4")
    fg_rgb = _hex_to_rgb(colors.get("text", "#e2e8f0"))

    def _quantize(px: tuple[int, int, int, int]) -> tuple[int, int, int] | None:
        r, g, b, a = px
        if a < 64:
            return None
        lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
        if lum < 0.12:
            return primary_rgb
        if lum < 0.35:
            return secondary_rgb
        if lum < 0.65:
            return mid_rgb
        return fg_rgb

    img = Image.open(logo_png).convert("RGBA")
    bbox = img.split()[3].getbbox()
    if bbox:
        img = img.crop(bbox)

    cols = 36
    w, h = img.size
    px_rows = max(24, round(cols * (h / w) * 0.96))
    if px_rows % 2 == 1:
        px_rows += 1
    small = img.resize((cols, px_rows), Image.Resampling.LANCZOS)

    lines: list[str] = []
    for y in range(0, px_rows, 2):
        parts: list[str] = []
        last_non_space = -1
        for x in range(cols):
            t_rgb = _quantize(small.getpixel((x, y)))
            b_rgb = _quantize(small.getpixel((x, y + 1)))
            if t_rgb is None and b_rgb is None:
                parts.append(" ")
            elif t_rgb == b_rgb:
                tr, tg, tb = t_rgb
                parts.append(f"\x1b[38;2;{tr};{tg};{tb}m█\x1b[0m")
                last_non_space = x
            elif t_rgb is not None and b_rgb is None:
                tr, tg, tb = t_rgb
                parts.append(f"\x1b[38;2;{tr};{tg};{tb}m▀\x1b[0m")
                last_non_space = x
            elif t_rgb is None and b_rgb is not None:
                br, bg, bb = b_rgb
                parts.append(f"\x1b[38;2;{br};{bg};{bb}m▄\x1b[0m")
                last_non_space = x
            else:
                tr, tg, tb = t_rgb
                br, bg, bb = b_rgb
                parts.append(f"\x1b[38;2;{tr};{tg};{tb};48;2;{br};{bg};{bb}m▀\x1b[0m")
                last_non_space = x
        lines.append("".join(parts[: last_non_space + 1]) if last_non_space >= 0 else "")

    while lines and not lines[0]:
        lines.pop(0)
    while lines and not lines[-1]:
        lines.pop()

    out_txt.parent.mkdir(parents=True, exist_ok=True)
    out_txt.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return True


def update_fastfetch(colors: dict) -> None:
    primary = colors.get("accent", "#5b8def")
    secondary = colors.get("accentActive") or colors.get("accentHover") or colors.get("info") or primary
    muted_fg = colors.get("textMuted") or colors.get("textSecondary") or "#7c8ca3"

    FASTFETCH_CONFIG.parent.mkdir(parents=True, exist_ok=True)
    if FASTFETCH_CONFIG.is_file():
        raw = FASTFETCH_CONFIG.read_text(encoding="utf-8")
        try:
            data = json.loads(strip_jsonc_comments(raw))
        except json.JSONDecodeError:
            data = {}
    else:
        data = {}

    if not isinstance(data, dict):
        data = {}

    data.setdefault("$schema", "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json")
    if not data.get("modules"):
        data["modules"] = list(DEFAULT_FASTFETCH_MODULES)

    logo = data.setdefault("logo", {})
    if not isinstance(logo, dict):
        logo = {}
        data["logo"] = logo
    cat_ascii = HOME / ".config" / "fastfetch" / "cat-ascii.txt"
    cat_png = HOME / ".config" / "fastfetch" / "logo.png"
    cat_gif = HOME / ".config" / "fastfetch" / "logo.gif"
    cat_img = cat_png if cat_png.is_file() else (cat_gif if cat_gif.is_file() else None)

    rendered = _render_cat_halfblocks(cat_png, cat_ascii, colors) if cat_png.is_file() else False

    if rendered or cat_ascii.is_file():
        data["logo"] = {
            "type": "file-raw",
            "source": "~/.config/fastfetch/cat-ascii.txt",
            "padding": {
                "top": 1,
                "left": 2,
                "right": 3,
            },
        }
    elif cat_img is not None:
        data["logo"] = {
            "type": "kitty",
            "source": str(cat_img),
            "width": 26,
            "padding": {
                "top": 1,
                "left": 2,
                "right": 3,
            },
        }
    else:
        logo_type = str(logo.get("type", "")).strip().lower()
        if logo_type not in IMAGE_LOGO_TYPES:
            logo_file = HOME / ".config" / "fastfetch" / "logo.txt"
            if logo_file.is_file() and "source" not in logo:
                logo.setdefault("type", "file")
                logo.setdefault("source", "~/.config/fastfetch/logo.txt")
                logo.setdefault("padding", {"top": 1, "right": 3})
            logo_color = logo.setdefault("color", {})
            if not isinstance(logo_color, dict):
                logo_color = {}
                logo["color"] = logo_color
            logo_color["1"] = primary
            logo_color["2"] = secondary
            logo_color["3"] = muted_fg

    display = data.setdefault("display", {})
    if not isinstance(display, dict):
        display = {}
        data["display"] = display
    display.setdefault("separator", " ")
    display_color = display.setdefault("color", {})
    if not isinstance(display_color, dict):
        display_color = {}
        display["color"] = display_color
    display_color["keys"] = primary
    display_color["title"] = secondary

    FASTFETCH_CONFIG.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def write_nvim_theme(theme_id: str, colors: dict) -> None:
    bg = colors.get("background", "#121721")
    bg_dark = colors.get("backgroundDark", bg)
    surface = colors.get("surface", "#18202c")
    surface_hover = colors.get("surfaceHover", surface)
    border = colors.get("border", surface_hover)
    fg = colors.get("text", "#e2e8f0")
    fg_sec = colors.get("textSecondary", fg)
    muted = colors.get("textMuted", "#7c8ca3")
    primary = colors.get("accent", "#5b8def")
    secondary = colors.get("accentActive") or colors.get("accentHover") or colors.get("info") or primary

    err = colors.get("error", "#f87171")
    warn = colors.get("warning", "#fbbf24")
    info = colors.get("info", secondary)
    ok = colors.get("success", "#4ade80")

    syntax = colors.get("syntax", {}) if isinstance(colors.get("syntax"), dict) else {}
    s_comment = syntax.get("comment", muted)
    s_string = syntax.get("string", ok)
    s_keyword = syntax.get("keyword", secondary)
    s_func = syntax.get("func", primary)
    s_type = syntax.get("type", warn)
    s_const = syntax.get("constant", secondary)
    s_num = syntax.get("number", s_const)
    s_op = syntax.get("operator", fg_sec)

    lua_content = f'''-- Auto-generated by sync-terminal-theme.py for Sunflower theme: {theme_id}
local M = {{}}

M.palette = {{
  background = "{bg}",
  background_dark = "{bg_dark}",
  surface = "{surface}",
  surface_hover = "{surface_hover}",
  border = "{border}",
  foreground = "{fg}",
  foreground_secondary = "{fg_sec}",
  muted = "{muted}",
  primary = "{primary}",
  secondary = "{secondary}",
  error = "{err}",
  warning = "{warn}",
  info = "{info}",
  success = "{ok}",
}}

function M.apply()
  local p = M.palette
  local function hl(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end

  -- Core UI & LazyVim surfaces
  hl("Normal", {{ fg = p.foreground, bg = p.background }})
  hl("NormalNC", {{ fg = p.foreground_secondary, bg = p.background }})
  hl("NormalFloat", {{ fg = p.foreground, bg = p.surface }})
  hl("FloatBorder", {{ fg = p.primary, bg = p.surface }})
  hl("FloatTitle", {{ fg = p.secondary, bg = p.surface, bold = true }})
  hl("SignColumn", {{ fg = p.muted, bg = p.background }})
  hl("LineNr", {{ fg = p.muted, bg = p.background }})
  hl("LineNrAbove", {{ fg = p.muted, bg = p.background }})
  hl("LineNrBelow", {{ fg = p.muted, bg = p.background }})
  hl("CursorLine", {{ bg = p.surface }})
  hl("CursorLineNr", {{ fg = p.primary, bg = p.surface, bold = true }})
  hl("EndOfBuffer", {{ fg = p.background, bg = p.background }})
  hl("Visual", {{ bg = p.surface_hover }})
  hl("Search", {{ fg = p.background_dark, bg = p.primary }})
  hl("IncSearch", {{ fg = p.background_dark, bg = p.secondary, bold = true }})
  hl("CurSearch", {{ fg = p.background_dark, bg = p.secondary, bold = true }})
  hl("MatchParen", {{ fg = p.secondary, bg = p.surface_hover, bold = true }})

  hl("StatusLine", {{ fg = p.foreground, bg = p.surface }})
  hl("StatusLineNC", {{ fg = p.muted, bg = p.background_dark }})
  hl("TabLine", {{ fg = p.muted, bg = p.background_dark }})
  hl("TabLineFill", {{ bg = p.background_dark }})
  hl("TabLineSel", {{ fg = p.background_dark, bg = p.primary, bold = true }})
  hl("WinSeparator", {{ fg = p.border, bg = p.background }})
  hl("VertSplit", {{ fg = p.border, bg = p.background }})

  hl("Pmenu", {{ fg = p.foreground, bg = p.surface }})
  hl("PmenuSel", {{ fg = p.background_dark, bg = p.primary, bold = true }})
  hl("PmenuSbar", {{ bg = p.surface_hover }})
  hl("PmenuThumb", {{ bg = p.muted }})

  -- Neo-tree
  hl("NeoTreeNormal", {{ fg = p.foreground, bg = p.background_dark }})
  hl("NeoTreeNormalNC", {{ fg = p.foreground_secondary, bg = p.background_dark }})
  hl("NeoTreeEndOfBuffer", {{ fg = p.background_dark, bg = p.background_dark }})
  hl("NeoTreeWinSeparator", {{ fg = p.border, bg = p.background_dark }})
  hl("NeoTreeRootName", {{ fg = p.secondary, bold = true }})
  hl("NeoTreeDirectoryName", {{ fg = p.primary }})
  hl("NeoTreeDirectoryIcon", {{ fg = p.primary }})
  hl("NeoTreeFileNameOpened", {{ fg = p.secondary, bold = true }})
  hl("NeoTreeCursorLine", {{ bg = p.surface_hover }})

  -- Telescope
  hl("TelescopeNormal", {{ fg = p.foreground, bg = p.surface }})
  hl("TelescopeBorder", {{ fg = p.primary, bg = p.surface }})
  hl("TelescopeTitle", {{ fg = p.secondary, bg = p.surface, bold = true }})
  hl("TelescopePromptNormal", {{ fg = p.foreground, bg = p.surface_hover }})
  hl("TelescopePromptBorder", {{ fg = p.primary, bg = p.surface_hover }})
  hl("TelescopePromptTitle", {{ fg = p.background_dark, bg = p.primary, bold = true }})
  hl("TelescopeResultsNormal", {{ fg = p.foreground, bg = p.surface }})
  hl("TelescopePreviewNormal", {{ fg = p.foreground, bg = p.background_dark }})
  hl("TelescopeSelection", {{ fg = p.foreground, bg = p.surface_hover, bold = true }})
  hl("TelescopeMatching", {{ fg = p.secondary, bold = true }})

  -- Lazy / Mason / WhichKey / Notify
  hl("LazyNormal", {{ fg = p.foreground, bg = p.surface }})
  hl("MasonNormal", {{ fg = p.foreground, bg = p.surface }})
  hl("WhichKeyFloat", {{ fg = p.foreground, bg = p.surface }})
  hl("NotifyBackground", {{ bg = p.background }})

  hl("Title", {{ fg = p.primary, bold = true }})
  hl("Directory", {{ fg = p.primary }})
  hl("NonText", {{ fg = p.muted }})
  hl("SpecialKey", {{ fg = p.muted }})

  -- Syntax & Treesitter accents
  hl("Comment", {{ fg = "{s_comment}", italic = true }})
  hl("String", {{ fg = "{s_string}" }})
  hl("Keyword", {{ fg = "{s_keyword}" }})
  hl("Statement", {{ fg = "{s_keyword}" }})
  hl("Function", {{ fg = "{s_func}" }})
  hl("Identifier", {{ fg = p.foreground }})
  hl("Type", {{ fg = "{s_type}" }})
  hl("Constant", {{ fg = "{s_const}" }})
  hl("Number", {{ fg = "{s_num}" }})
  hl("Operator", {{ fg = "{s_op}" }})
  hl("Special", {{ fg = p.secondary }})
  hl("PreProc", {{ fg = p.secondary }})

  hl("@comment", {{ link = "Comment" }})
  hl("@string", {{ link = "String" }})
  hl("@keyword", {{ link = "Keyword" }})
  hl("@function", {{ link = "Function" }})
  hl("@function.method", {{ link = "Function" }})
  hl("@type", {{ link = "Type" }})
  hl("@constant", {{ link = "Constant" }})
  hl("@number", {{ link = "Number" }})
  hl("@operator", {{ link = "Operator" }})
  hl("@variable", {{ fg = p.foreground }})
  hl("@property", {{ fg = p.primary }})

  hl("DiagnosticError", {{ fg = p.error }})
  hl("DiagnosticWarn", {{ fg = p.warning }})
  hl("DiagnosticInfo", {{ fg = p.info }})
  hl("DiagnosticHint", {{ fg = p.muted }})
end

M.apply()

local augroup = vim.api.nvim_create_augroup("SunflowerThemeSync", {{ clear = true }})
vim.api.nvim_create_autocmd("ColorScheme", {{
  group = augroup,
  callback = function()
    vim.schedule(function()
      local ok, mod = pcall(require, "theme_sync")
      if ok and mod and mod.apply then
        mod.apply()
      end
    end)
  end,
}})

return M
'''
    NVIM_THEME_LUA.parent.mkdir(parents=True, exist_ok=True)
    NVIM_THEME_LUA.write_text(lua_content, encoding="utf-8")


def lighten_hex(hex_color: str, factor: float = 0.40) -> str:
    """Blend a #RRGGBB color toward white by `factor` (0.0 - 1.0)."""
    s = hex_color.strip().lstrip("#")
    if len(s) != 6:
        return hex_color
    try:
        r = int(s[0:2], 16)
        g = int(s[2:4], 16)
        b = int(s[4:6], 16)
    except ValueError:
        return hex_color
    r = min(255, round(r + (255 - r) * factor))
    g = min(255, round(g + (255 - g) * factor))
    b = min(255, round(b + (255 - b) * factor))
    return f"#{r:02x}{g:02x}{b:02x}"


def write_eww_theme(theme_id: str, colors: dict) -> None:
    fg = colors.get("text", "#e2e8f0")
    muted = colors.get("textMuted", "#7c8ca3")
    primary = colors.get("accent", "#5b8def")
    secondary = colors.get("accentActive") or colors.get("accentHover") or colors.get("info") or primary
    bg = colors.get("background", "#121721")

    fg_light = lighten_hex(fg, 0.45)
    primary_light = lighten_hex(primary, 0.40)

    scss_content = f"""// Auto-generated by sync-terminal-theme.py for Sunflower theme: {theme_id}
$theme-fg: {fg};
$theme-fg-light: {fg_light};
$theme-muted: {muted};
$theme-primary: {primary};
$theme-primary-light: {primary_light};
$theme-secondary: {secondary};
$theme-bg: {bg};
"""
    EWW_THEME_SCSS.parent.mkdir(parents=True, exist_ok=True)
    EWW_THEME_SCSS.write_text(scss_content, encoding="utf-8")


def reload_eww() -> None:
    if os.name != "posix":
        return
    running = subprocess.run(
        ["pgrep", "-x", "eww"],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if running.returncode == 0:
        subprocess.run(
            ["eww", "reload"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def update_cava(colors: dict) -> None:
    CAVA_CONFIG.parent.mkdir(parents=True, exist_ok=True)
    if CAVA_CONFIG.is_symlink() and not CAVA_CONFIG.exists():
        CAVA_CONFIG.unlink()

    primary = colors.get("accent", "#5b8def")
    hover = colors.get("accentHover") or primary
    secondary = colors.get("accentActive") or colors.get("info") or primary
    highlight = lighten_hex(secondary, 0.30)

    color_block = (
        "[color]\n"
        "background = 'default'\n"
        "gradient = 1\n"
        "gradient_count = 4\n"
        f"gradient_color_1 = '{primary}'\n"
        f"gradient_color_2 = '{hover}'\n"
        f"gradient_color_3 = '{secondary}'\n"
        f"gradient_color_4 = '{highlight}'\n"
    )

    if CAVA_CONFIG.is_file():
        raw = CAVA_CONFIG.read_text(encoding="utf-8")
        section_re = re.compile(r"(?ms)^\[color\]\s*\n.*?(?=^\[|\Z)")
        if section_re.search(raw):
            updated = section_re.sub(color_block.rstrip("\n") + "\n", raw, count=1)
        else:
            sep = "" if (not raw or raw.endswith("\n\n")) else ("\n" if raw.endswith("\n") else "\n\n")
            updated = raw + sep + color_block
    else:
        updated = (
            "[general]\n"
            "framerate = 60\n"
            "bars = 0\n"
            "\n"
            "[input]\n"
            "method = pipewire\n"
            "source = auto\n"
            "\n"
            "[output]\n"
            "method = ncurses\n"
            "\n"
            "[smoothing]\n"
            "monstercat = 1\n"
            "waves = 0\n"
            "\n"
            + color_block
        )

    CAVA_CONFIG.write_text(updated, encoding="utf-8")


def signal_cava() -> None:
    if os.name != "posix":
        return
    subprocess.run(["pkill", "-USR1", "-x", "cava"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def signal_nvim() -> None:
    if os.name != "posix":
        return
    subprocess.run(["pkill", "-USR1", "-x", "nvim"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def _hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    h = hex_color.lstrip("#")
    if len(h) == 8:
        h = h[2:]
    if len(h) != 6:
        return 18, 23, 33
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _luminance(hex_color: str) -> float:
    r, g, b = _hex_to_rgb(hex_color)
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0


def _step_lightness(hex_color: str, delta_l: float) -> str:
    r, g, b = _hex_to_rgb(hex_color)
    h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
    nl = max(0.02, min(0.95, l + delta_l))
    nr, ng, nb = colorsys.hls_to_rgb(h, nl, s)
    return "#{:02X}{:02X}{:02X}".format(int(round(nr * 255)), int(round(ng * 255)), int(round(nb * 255)))


def write_pywalfox_colors(theme_id: str, theme_data: dict) -> None:
    colors = theme_data.get("colors", {})

    bg = colors.get("background", "#121721")
    bg_dark = colors.get("backgroundDark", bg)
    surface = colors.get("surface", "#18202c")
    surface_hover = colors.get("surfaceHover", surface)
    fg = colors.get("text", "#e2e8f0")
    fg_sec = colors.get("textSecondary", fg)
    accent = colors.get("accent", "#5b8def")
    accent_hover = colors.get("accentHover", accent)
    accent_active = colors.get("accentActive", accent_hover)

    darkest_candidate = bg_dark if _luminance(bg_dark) <= _luminance(bg) else bg
    frame_base = _step_lightness(darkest_candidate, -0.03) if _luminance(darkest_candidate) > 0.04 else darkest_candidate
    toolbar_base = _step_lightness(frame_base, 0.07)
    surface_base = surface if _luminance(surface) > _luminance(toolbar_base) else _step_lightness(frame_base, 0.11)

    wallpaper = ""
    if WALLPAPER_STATE.is_file():
        wallpaper = WALLPAPER_STATE.read_text(encoding="utf-8").strip()

    payload = {
        "wallpaper": wallpaper,
        "alpha": "100",
        "special": {
            "background": toolbar_base,
            "foreground": fg,
            "cursor": accent,
        },
        "colors": {
            "color0": frame_base,
            "color1": accent,
            "color2": accent,
            "color3": colors.get("terminalYellow", accent_active),
            "color4": accent,
            "color5": colors.get("terminalMagenta", accent_active),
            "color6": colors.get("terminalCyan", accent_hover),
            "color7": fg_sec,
            "color8": surface_base,
            "color9": colors.get("terminalBrightRed", accent),
            "color10": accent,
            "color11": colors.get("terminalBrightYellow", accent_active),
            "color12": accent,
            "color13": colors.get("terminalBrightMagenta", accent_active),
            "color14": colors.get("terminalBrightCyan", accent_hover),
            "color15": fg,
        },
    }

    WAL_COLORS_JSON.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = WAL_COLORS_JSON.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp_path, WAL_COLORS_JSON)


def trigger_pywalfox_update() -> None:
    if shutil.which("pywalfox") is None:
        return
    subprocess.Popen(
        ["pywalfox", "update"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def _hex_to_hypr_rgba(hex_color: str, alpha_hex: str = "ff") -> str:
    r, g, b = _hex_to_rgb(hex_color)
    return f"rgba({r:02x}{g:02x}{b:02x}{alpha_hex})"


def write_hypr_theme(theme_id: str, colors: dict) -> tuple[str, str]:
    primary = colors.get("accent", "#5b8def")
    secondary = colors.get("accentActive") or colors.get("accentHover") or colors.get("info") or primary
    border_color = colors.get("border") or colors.get("surfaceHover") or colors.get("surface", "#18202c")

    c1 = _hex_to_hypr_rgba(primary, "ee")
    c2 = _hex_to_hypr_rgba(secondary, "ee")
    inactive = _hex_to_hypr_rgba(border_color, "66")

    active_expr = f"{c1} {c2} 45deg"

    conf_content = (
        f"# Auto-generated by sync-terminal-theme.py for Sunflower theme: {theme_id}\n"
        f"$active_border = {active_expr}\n"
        f"$inactive_border = {inactive}\n"
    )
    HYPR_THEME_CONF.parent.mkdir(parents=True, exist_ok=True)
    HYPR_THEME_CONF.write_text(conf_content, encoding="utf-8")

    lua_content = (
        f"-- Auto-generated by sync-terminal-theme.py for Sunflower theme: {theme_id}\n"
        "hl.config({\n"
        "    general = {\n"
        "        col = {\n"
        f'            active_border = {{ colors = {{ "{c1}", "{c2}" }}, angle = 45 }},\n'
        f'            inactive_border = "{inactive}",\n'
        "        },\n"
        "    },\n"
        "})\n"
    )
    HYPR_THEME_LUA.parent.mkdir(parents=True, exist_ok=True)
    HYPR_THEME_LUA.write_text(lua_content, encoding="utf-8")

    return active_expr, inactive


def reload_hyprland() -> None:
    if os.name != "posix" or shutil.which("hyprctl") is None:
        return
    subprocess.run(
        ["hyprctl", "reload"],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


PIXEL_ART_ICONS: dict[str, list[str]] = {
    "lock": [
        "................",
        ".....######.....",
        "....########....",
        "....##....##....",
        "....##....##....",
        "....##....##....",
        "..############..",
        "..############..",
        "..#####..#####..",
        "..####....####..",
        "..####....####..",
        "..#####..#####..",
        "..#####..#####..",
        "..############..",
        "..############..",
        "................",
    ],
    "logout": [
        "................",
        "..########......",
        "..########......",
        "..##............",
        "..##.....##.....",
        "..##......##....",
        "..##.......##...",
        "..##..########..",
        "..##..########..",
        "..##.......##...",
        "..##......##....",
        "..##.....##.....",
        "..##............",
        "..########......",
        "..########......",
        "................",
    ],
    "suspend": [
        "................",
        "......#####.....",
        "....######......",
        "...#####........",
        "..#####.........",
        "..####..........",
        ".#####..........",
        ".#####..........",
        ".#####..........",
        ".#####..........",
        "..####..........",
        "..#####.........",
        "...#####........",
        "....######......",
        "......#####.....",
        "................",
    ],
    "hibernate": [
        "................",
        ".......##.......",
        "...##..##..##...",
        "....########....",
        "..#..######..#..",
        "..###.####.###..",
        "...##########...",
        ".##############.",
        ".##############.",
        "...##########...",
        "..###.####.###..",
        "..#..######..#..",
        "....########....",
        "...##..##..##...",
        ".......##.......",
        "................",
    ],
    "shutdown": [
        ".......##.......",
        ".......##.......",
        "....##.##.##....",
        "...###.##.###...",
        "..##...##...##..",
        ".##....##....##.",
        ".##....##....##.",
        ".##..........##.",
        ".##..........##.",
        ".##..........##.",
        ".##..........##.",
        "..##........##..",
        "...###....###...",
        "....########....",
        "......####......",
        "................",
    ],
    "reboot": [
        "................",
        ".....######..#..",
        "...#########.##.",
        "..###......####.",
        ".##........#####",
        ".##.............",
        ".##.............",
        ".##..........##.",
        ".##..........##.",
        ".##..........##.",
        ".##..........##.",
        "..##........##..",
        "...###....###...",
        "....########....",
        "......####......",
        "................",
    ],
}


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def _write_pixel_icon_png(path: Path, grid: list[str], hex_color: str, scale: int = 6) -> None:
    r, g, b = _hex_to_rgb(hex_color)
    fg_px = bytes((r, g, b, 255))
    bg_px = b"\x00\x00\x00\x00"
    size = 16 * scale

    raw_rows = bytearray()
    for row in grid:
        row_bytes = bytearray()
        for ch in row:
            px = fg_px if ch == "#" else bg_px
            row_bytes.extend(px * scale)
        for _ in range(scale):
            raw_rows.append(0)
            raw_rows.extend(row_bytes)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), 9)
    png_bytes = b"\x89PNG\r\n\x1a\n" + _png_chunk(b"IHDR", ihdr) + _png_chunk(b"IDAT", idat) + _png_chunk(b"IEND", b"")
    path.write_bytes(png_bytes)


def write_wlogout_icons(fg: str, accent: str) -> None:
    WLOGOUT_ICONS_DIR.mkdir(parents=True, exist_ok=True)
    for name, grid in PIXEL_ART_ICONS.items():
        _write_pixel_icon_png(WLOGOUT_ICONS_DIR / f"{name}.png", grid, fg)
        _write_pixel_icon_png(WLOGOUT_ICONS_DIR / f"{name}-accent.png", grid, accent)


def write_wlogout_grain_svg() -> None:
    svg_content = """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <filter id="grain">
    <feTurbulence type="fractalNoise" baseFrequency="0.8" numOctaves="3" stitchTiles="stitch"/>
    <feColorMatrix type="saturate" values="0"/>
  </filter>
  <rect width="128" height="128" filter="url(#grain)" opacity="0.06"/>
</svg>
"""
    WLOGOUT_DIR.mkdir(parents=True, exist_ok=True)
    WLOGOUT_GRAIN_SVG.write_text(svg_content, encoding="utf-8")


def write_wlogout_style(theme_id: str, colors: dict) -> None:
    fg = colors.get("text", "#e2e8f0")
    accent = colors.get("accent", "#5b8def")
    ac_r, ac_g, ac_b = _hex_to_rgb(accent)

    write_wlogout_icons(fg, accent)
    write_wlogout_grain_svg()

    icon_rules = "\n".join(
        f'#{name} {{ background-image: image(url("{WLOGOUT_ICONS_DIR / f"{name}.png"}")); }}\n'
        f'#{name}:hover, #{name}:focus, #{name}:active {{ background-image: image(url("{WLOGOUT_ICONS_DIR / f"{name}-accent.png"}")); }}'
        for name in PIXEL_ART_ICONS
    )

    css_content = f"""/* Auto-generated by sync-terminal-theme.py for Sunflower theme: {theme_id} */
* {{
  font-family: "Ndot 57", "Ndot 55", monospace;
  font-size: 16px;
  letter-spacing: 2px;
  background-image: none;
  box-shadow: none;
}}

window {{
  background-color: rgba(8, 10, 14, 0.32);
  background-image: url("{WLOGOUT_GRAIN_SVG}");
  background-repeat: repeat;
}}

button {{
  color: {fg};
  background-color: rgba(18, 20, 26, 0.45);
  border: 1px solid rgba(255, 255, 255, 0.14);
  border-radius: 12px;
  margin: 12px;
  padding: 18px;
  background-repeat: no-repeat;
  background-position: center 38%;
  background-size: 64px;
  transition: all 180ms ease;
}}

button:focus,
button:active,
button:hover {{
  color: {accent};
  background-color: rgba({ac_r}, {ac_g}, {ac_b}, 0.18);
  border: 1px solid {accent};
  box-shadow: 0 0 18px rgba({ac_r}, {ac_g}, {ac_b}, 0.35);
  outline-style: none;
}}

{icon_rules}
"""
    WLOGOUT_DIR.mkdir(parents=True, exist_ok=True)
    WLOGOUT_STYLE_CSS.write_text(css_content, encoding="utf-8")


def main() -> int:
    arg_theme = sys.argv[1] if len(sys.argv) > 1 else None
    theme_id = resolve_theme_id(arg_theme)
    theme_data = load_theme(theme_id)
    colors = theme_data.get("colors", {})

    update_fastfetch(colors)
    write_nvim_theme(theme_id, colors)
    write_eww_theme(theme_id, colors)
    write_pywalfox_colors(theme_id, theme_data)
    trigger_pywalfox_update()
    update_cava(colors)
    write_hypr_theme(theme_id, colors)
    write_wlogout_style(theme_id, colors)
    reload_hyprland()
    signal_nvim()
    signal_cava()
    reload_eww()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
