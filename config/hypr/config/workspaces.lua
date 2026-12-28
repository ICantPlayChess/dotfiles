-- Workspace rules wiki https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Add your workspace rules here. Increment the workspace number as you go. Do not have duplicate workspaces.
local function detect_internal_monitor()
    local handle = io.popen("grep -l '^connected$' /sys/class/drm/card*-*/status 2>/dev/null")
    if handle then
        local first_connected = nil
        for line in handle:lines() do
            local name = line:match("/card%d+%-(.+)/status$")
            if name then
                if not first_connected then
                    first_connected = name
                end
                if name == MONITOR2 or name:match("^eDP%-") or name:match("^LVDS%-") then
                    handle:close()
                    return name
                end
            end
        end
        handle:close()
        if first_connected then
            return first_connected
        end
    end
    return MONITOR2
end

local int_monitor = detect_internal_monitor()

local function detect_external_monitor()
    local candidates = { MONITOR1, "DP-1", "HDMI-A-1" }
    for _, name in ipairs(candidates) do
        if name and name ~= "" and name ~= int_monitor then
            local handle = io.popen("grep -qx 'connected' /sys/class/drm/card*-" .. name .. "/status 2>/dev/null && echo yes")
            if handle then
                local out = handle:read("*a") or ""
                handle:close()
                if out:match("yes") then
                    return name
                end
            end
        end
    end

    local handle = io.popen("grep -l '^connected$' /sys/class/drm/card*-*/status 2>/dev/null")
    if handle then
        for line in handle:lines() do
            local name = line:match("/card%d+%-(.+)/status$")
            if name and name ~= int_monitor then
                handle:close()
                return name
            end
        end
        handle:close()
    end

    return nil
end

local ext_monitor = detect_external_monitor()

if ext_monitor then
    hl.workspace_rule({ workspace = "name:gaming", monitor = ext_monitor, default = true })
    hl.workspace_rule({ workspace = "1", monitor = ext_monitor, default = true, persistent = true })
    hl.workspace_rule({ workspace = "2", monitor = ext_monitor, persistent = true })
    hl.workspace_rule({ workspace = "3", monitor = ext_monitor, persistent = true })
    hl.workspace_rule({ workspace = "4", monitor = ext_monitor, persistent = true })
    hl.workspace_rule({ workspace = "5", monitor = ext_monitor, persistent = true })
    hl.workspace_rule({ workspace = "6", monitor = int_monitor, default = true, persistent = true })
    hl.workspace_rule({ workspace = "7", monitor = int_monitor, persistent = true })
    hl.workspace_rule({ workspace = "8", monitor = int_monitor, persistent = true })
    hl.workspace_rule({ workspace = "9", monitor = int_monitor, persistent = true })
    hl.workspace_rule({ workspace = "10", monitor = int_monitor, persistent = true })
else
    hl.workspace_rule({ workspace = "name:gaming", monitor = int_monitor, default = true })
    hl.workspace_rule({ workspace = "1", monitor = int_monitor, default = true, persistent = true })
    for i = 2, 10 do
        hl.workspace_rule({ workspace = tostring(i), monitor = int_monitor, persistent = true })
    end
end

-- For other layouts such as scrolling, see example below
-- hl.workspace_rule({ workspace = "1", monitor = MONITOR1, default = true, persistent = true, layout = "scrolling" })