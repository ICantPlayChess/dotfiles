-- Workspace rules wiki https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Add your workspace rules here. Increment the workspace number as you go. Do not have duplicate workspaces.
local function has_external_monitor()
    local handle = io.popen("cat /sys/class/drm/card*-" .. MONITOR1 .. "/status 2>/dev/null")
    if not handle then
        return false
    end
    local out = handle:read("*a") or ""
    handle:close()
    return out:match("connected") ~= nil and not out:match("disconnected")
end

if has_external_monitor() then
    hl.workspace_rule({ workspace = "name:gaming", monitor = PRIMARY_MONITOR, default = true })
    hl.workspace_rule({ workspace = "1", monitor = MONITOR1, default = true, persistent = true })
    hl.workspace_rule({ workspace = "2", monitor = MONITOR1, persistent = true })
    hl.workspace_rule({ workspace = "3", monitor = MONITOR1, persistent = true })
    hl.workspace_rule({ workspace = "4", monitor = MONITOR1, persistent = true })
    hl.workspace_rule({ workspace = "5", monitor = MONITOR1, persistent = true })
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
