-- Workspace rules wiki https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Add your workspace rules here. Increment the workspace number as you go. Do not have duplicate workspaces.
local function detect_external_monitor()
    local candidates = { MONITOR1, "DP-1", "HDMI-A-1" }
    for _, name in ipairs(candidates) do
        if name and name ~= "" and name ~= MONITOR2 then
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
            if name and name ~= MONITOR2 then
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
    hl.workspace_rule({ workspace = "6", monitor = MONITOR2, default = true, persistent = true })
    hl.workspace_rule({ workspace = "7", monitor = MONITOR2, persistent = true })
    hl.workspace_rule({ workspace = "8", monitor = MONITOR2, persistent = true })
    hl.workspace_rule({ workspace = "9", monitor = MONITOR2, persistent = true })
    hl.workspace_rule({ workspace = "10", monitor = MONITOR2, persistent = true })
else
    hl.workspace_rule({ workspace = "name:gaming", monitor = MONITOR2, default = true })
    hl.workspace_rule({ workspace = "1", monitor = MONITOR2, default = true, persistent = true })
    for i = 2, 10 do
        hl.workspace_rule({ workspace = tostring(i), monitor = MONITOR2, persistent = true })
    end
end

-- For other layouts such as scrolling, see example below
-- hl.workspace_rule({ workspace = "1", monitor = MONITOR1, default = true, persistent = true, layout = "scrolling" })