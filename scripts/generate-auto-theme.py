#!/usr/bin/env python3
"""Generate the dynamic 'auto' Sunflower theme from the active wallpaper."""

from __future__ import annotations

import colorsys
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HOME = Path.home()
SUNFLOWER_DIR = HOME / ".config" / "sunflower"
THEMES_DIR = SUNFLOWER_DIR / "themes"
THEMES_LIST = SUNFLOWER_DIR / "themes.list"
THEMES_JSON = SUNFLOWER_DIR / "themes.json"
WALLPAPER_STATE = HOME / ".cache" / "sunflower" / "current-wallpaper"
AUTO_THEME_PATH = THEMES_DIR / "auto.json"
THUMB_CACHE_DIR = HOME / ".cache" / "quickshell" / "wallpaper-thumbs"
VIDEO_EXTENSIONS = {".mp4", ".webm", ".mkv"}


def _clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return max(lo, min(hi, v))


def _hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    if len(h) == 8:
        h = h[2:]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _rgb_to_hex(r: float, g: float, b: float) -> str:
    return "#{:02X}{:02X}{:02X}".format(
        int(round(_clamp(r) * 255)),
        int(round(_clamp(g) * 255)),
        int(round(_clamp(b) * 255)),
    )


def _adjust_lightness(hex_color: str, delta_l: float, sat_scale: float = 1.0) -> str:
    r, g, b = _hex_to_rgb(hex_color)
    h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
    l = _clamp(l + delta_l, 0.02, 0.96)
    s = _clamp(s * sat_scale, 0.0, 1.0)
    nr, ng, nb = colorsys.hls_to_rgb(h, l, s)
    return _rgb_to_hex(nr, ng, nb)


def _luminance(hex_color: str) -> float:
    r, g, b = _hex_to_rgb(hex_color)
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0


def _palette_from_matugen(wallpaper: Path) -> dict[str, str] | None:
    try:
        proc = subprocess.run(
            ["matugen", "image", str(wallpaper), "-m", "dark", "-j", "hex", "--source-color-index", "0", "--dry-run"],
            check=True,
            capture_output=True,
            text=True,
            timeout=10,
        )
        data = json.loads(proc.stdout)
    except Exception:
        return None

    c = data.get("colors", {})
    if not isinstance(c, dict):
        return None

    def pick(key: str, fallback: str) -> str:
        val = c.get(key, {})
        if isinstance(val, dict):
            dark = val.get("dark", {})
            if isinstance(dark, dict) and isinstance(dark.get("color"), str):
                return dark["color"]
        return fallback

    bg = pick("background", "#111318")
    bg_dark = _adjust_lightness(bg, -0.03)
    surface = pick("surface_container", "#1B1E26")
    surface_hover = pick("surface_container_high", "#252934")
    surface_active = pick("surface_container_highest", "#303542")
    accent = pick("primary", "#8AB4F8")
    accent_hover = _adjust_lightness(accent, 0.06)
    accent_active = pick("tertiary", pick("secondary", accent_hover))
    accent_muted = pick("primary_container", "#2D3B55")
    accent_fg = pick("on_primary", "#0B0E14")
    if _luminance(accent) > 0.45 and _luminance(accent_fg) > 0.35:
        accent_fg = bg_dark
    fg = pick("on_surface", "#ECEFF4")
    fg_sec = pick("on_surface_variant", "#C2C8D6")
    fg_muted = pick("outline", "#8E95A5")
    border = pick("outline_variant", "#3A404E")
    error = pick("error", "#F28B82")

    return {
        "background": bg,
        "backgroundDark": bg_dark,
        "surface": surface,
        "surfaceHover": surface_hover,
        "surfaceActive": surface_active,
        "border": border,
        "borderFocus": accent,
        "separator": surface_hover,
        "text": fg,
        "textSecondary": fg_sec,
        "textMuted": fg_muted,
        "accent": accent,
        "accentHover": accent_hover,
        "accentActive": accent_active,
        "accentMuted": accent_muted,
        "accentForeground": accent_fg,
        "error": error,
    }


def _palette_from_pillow(wallpaper: Path) -> dict[str, str] | None:
    try:
        from PIL import Image
    except ImportError:
        return None

    try:
        with Image.open(wallpaper) as im:
            rgb = im.convert("RGB").resize((64, 64))
            quant = rgb.quantize(colors=6, method=Image.Quantize.MEDIANCUT).convert("RGB")
            pixels = list(quant.getdata())
    except Exception:
        return None

    if not pixels:
        return None

    # Pick the most saturated color as accent and the darkest muted color for background tint.
    best_sat = -1.0
    best_accent = (138, 180, 248)
    avg_h = 0.0
    for r, g, b in set(pixels):
        h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        score = s * (1.0 - abs(l - 0.58))
        if score > best_sat:
            best_sat = score
            best_accent = (r, g, b)
            avg_h = h

    ar, ag, ab = best_accent
    ah, al, asat = colorsys.rgb_to_hls(ar / 255.0, ag / 255.0, ab / 255.0)
    ar2, ag2, ab2 = colorsys.hls_to_rgb(ah, _clamp(max(al, 0.68), 0.58, 0.78), _clamp(max(asat, 0.55), 0.45, 0.88))
    accent = _rgb_to_hex(ar2, ag2, ab2)

    bg_r, bg_g, bg_b = colorsys.hls_to_rgb(avg_h, 0.07, 0.16)
    bg = _rgb_to_hex(bg_r, bg_g, bg_b)

    return {
        "background": bg,
        "backgroundDark": _adjust_lightness(bg, -0.025),
        "surface": _adjust_lightness(bg, 0.05),
        "surfaceHover": _adjust_lightness(bg, 0.09),
        "surfaceActive": _adjust_lightness(bg, 0.13),
        "border": _adjust_lightness(bg, 0.16),
        "borderFocus": accent,
        "separator": _adjust_lightness(bg, 0.10),
        "text": "#F2F4F8",
        "textSecondary": "#B8C0CE",
        "textMuted": "#7B8494",
        "accent": accent,
        "accentHover": _adjust_lightness(accent, 0.06),
        "accentActive": _adjust_lightness(accent, -0.08),
        "accentMuted": _adjust_lightness(accent, -0.35, 0.5),
        "accentForeground": "#0A0C10",
        "error": "#F28B82",
    }


def build_theme_json(palette: dict[str, str], wallpaper_name: str) -> dict:
    accent = palette["accent"]
    accent_hover = palette["accentHover"]
    accent_active = palette["accentActive"]
    bg_dark = palette["backgroundDark"]

    ar, ag, ab = _hex_to_rgb(palette["border"])
    border_translucent = "#{:02X}{:02X}{:02X}{:02X}".format(46, min(255, ar + 40), min(255, ag + 40), min(255, ab + 40))

    return {
        "id": "auto",
        "name": "Auto",
        "description": f"Dynamic palette extracted from {wallpaper_name}",
        "fonts": {
            "interface": "Inter",
            "terminal": "JetBrainsMono Nerd Font",
            "emoji": "Noto Color Emoji",
        },
        "colors": {
            **palette,
            "syntax": {
                "comment": palette["textMuted"],
                "variable": palette["text"],
                "parameter": accent_active,
                "property": accent,
                "func": accent_hover,
                "method": accent_hover,
                "keyword": accent,
                "keywordControl": palette["error"],
                "type": accent_active,
                "constant": accent_hover,
                "string": "#A6E3A1",
                "number": accent_active,
                "boolean": accent,
                "operator": palette["textSecondary"],
                "punctuation": palette["textMuted"],
                "tag": palette["error"],
                "attribute": accent_active,
                "namespace": accent,
                "builtin": accent_hover,
                "regex": accent_active,
                "special": accent_hover,
                "macro": accent,
            },
            "success": "#8FE3A5",
            "warning": "#FFD479",
            "info": accent,
            "terminalBlack": palette["surface"],
            "terminalRed": "#F38BA8",
            "terminalGreen": "#A6E3A1",
            "terminalYellow": "#F9E2AF",
            "terminalBlue": accent,
            "terminalMagenta": accent_active,
            "terminalCyan": accent_hover,
            "terminalWhite": palette["textSecondary"],
            "terminalBrightBlack": palette["surfaceActive"],
            "terminalBrightRed": "#F38BA8",
            "terminalBrightGreen": "#A6E3A1",
            "terminalBrightYellow": "#F9E2AF",
            "terminalBrightBlue": accent_hover,
            "terminalBrightMagenta": accent_active,
            "terminalBrightCyan": accent_hover,
            "terminalBrightWhite": palette["text"],
        },
        "ui": {
            "borderWidth": 1,
            "borderColor": border_translucent,
            "radius": 6,
            "radiusSmall": 4,
            "radiusLarge": 8,
            "iconSize": 16,
            "fontSize": 13,
            "fontSizeSmall": 10,
            "fontSizeLarge": 16,
            "glassOpacity": 0.78,
            "surfaceOpacity": 0.38,
            "glassLuminosity": 0.18,
            "glassGradientOpacity": 0.055,
            "glassGrainOpacity": 0.012,
            "glassSpecularOpacity": 0.13,
            "glassLensOpacity": 0.09,
            "glassDepthOpacity": 0.07,
            "glassRimOpacity": 0.11,
            "glassClarity": 0.10,
            "shadowOpacity": 0.24,
            "windowOpacity": 0.96,
            "terminalOpacity": 0.52,
            "editorFloatBlend": 12,
            "clock": {
                "hour": "foreground",
                "separator": "foregroundMuted",
                "minute": "accent",
                "second": "foregroundFaint",
            },
        },
    }


def ensure_auto_registered(theme_payload: dict) -> None:
    if THEMES_LIST.is_file():
        lines = [ln for ln in THEMES_LIST.read_text(encoding="utf-8").splitlines() if ln.strip()]
        filtered = [ln for ln in lines if ln.split("\t")[0].strip() != "auto"]
        THEMES_LIST.write_text("\n".join(["auto\tAuto", *filtered]) + "\n", encoding="utf-8")

    if THEMES_JSON.is_file():
        try:
            catalogue = json.loads(THEMES_JSON.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            catalogue = {}
        themes = catalogue.setdefault("themes", {})
        if isinstance(themes, dict):
            themes["auto"] = {
                "name": "Auto",
                "description": theme_payload["description"],
                "colors": theme_payload["colors"],
            }
            tmp = THEMES_JSON.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(catalogue, indent=2) + "\n", encoding="utf-8")
            os.replace(tmp, THEMES_JSON)


def _extract_video_frame(video: Path, output: Path) -> bool:
    for timestamp in ("00:00:01", "00:00:00"):
        try:
            subprocess.run(
                [
                    "ffmpeg",
                    "-nostdin",
                    "-y",
                    "-loglevel",
                    "error",
                    "-ss",
                    timestamp,
                    "-i",
                    str(video),
                    "-vframes",
                    "1",
                    "-q:v",
                    "3",
                    str(output),
                ],
                check=True,
                capture_output=True,
                timeout=15,
            )
            if output.is_file() and output.stat().st_size > 0:
                return True
        except Exception:
            continue
    return False


def _resolve_image_source(wallpaper: Path) -> tuple[Path | None, Path | None]:
    if wallpaper.suffix.lower() not in VIDEO_EXTENSIONS:
        return wallpaper, None

    digest = hashlib.md5(str(wallpaper).encode("utf-8")).hexdigest()
    cached_thumb = THUMB_CACHE_DIR / f"{digest}.jpg"
    try:
        if cached_thumb.is_file() and cached_thumb.stat().st_mtime >= wallpaper.stat().st_mtime:
            return cached_thumb, None
        THUMB_CACHE_DIR.mkdir(parents=True, exist_ok=True)
        if _extract_video_frame(wallpaper, cached_thumb):
            return cached_thumb, None
    except Exception:
        pass

    fd, tmp_name = tempfile.mkstemp(prefix="qs-auto-theme-", suffix=".jpg", dir="/tmp")
    os.close(fd)
    tmp_path = Path(tmp_name)
    if _extract_video_frame(wallpaper, tmp_path):
        return tmp_path, tmp_path

    tmp_path.unlink(missing_ok=True)
    return None, None


def main() -> int:
    wallpaper_arg = sys.argv[1].strip() if len(sys.argv) > 1 else ""
    if not wallpaper_arg and WALLPAPER_STATE.is_file():
        wallpaper_arg = WALLPAPER_STATE.read_text(encoding="utf-8").strip()

    wallpaper = Path(wallpaper_arg) if wallpaper_arg else None
    palette = None
    name = "default"
    if wallpaper and wallpaper.is_file():
        name = wallpaper.name
        image_source, temp_frame = _resolve_image_source(wallpaper)
        try:
            if image_source is not None and image_source.is_file():
                palette = _palette_from_matugen(image_source) or _palette_from_pillow(image_source)
        finally:
            if temp_frame is not None:
                temp_frame.unlink(missing_ok=True)

    if palette is None:
        palette = {
            "background": "#121721",
            "backgroundDark": "#0d1119",
            "surface": "#18202c",
            "surfaceHover": "#1f2a3a",
            "surfaceActive": "#263447",
            "border": "#2a374d",
            "borderFocus": "#5b8def",
            "separator": "#222d3f",
            "text": "#e2e8f0",
            "textSecondary": "#b8c4d4",
            "textMuted": "#7c8ca3",
            "accent": "#5b8def",
            "accentHover": "#60a5fa",
            "accentActive": "#818cf8",
            "accentMuted": "#253659",
            "accentForeground": "#0d1119",
            "error": "#f87171",
        }

    theme_payload = build_theme_json(palette, name)
    THEMES_DIR.mkdir(parents=True, exist_ok=True)
    tmp = AUTO_THEME_PATH.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(theme_payload, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, AUTO_THEME_PATH)

    ensure_auto_registered(theme_payload)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
