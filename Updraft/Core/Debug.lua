-- Debug tools: /ff debug and /ff fps.
-- /ff debug logs the route key at each flight (ticket #4: check that the nodeIDs stay
-- the same after a new login) and shows an FPS line under the game.

local _, ns = ...

local oldMaxFps

local RouteNodes = ns.Flight.RouteNodes

local hooked = false
local function Hook()
    if hooked or not TakeTaxiNode then return end
    hooked = true
    hooksecurefunc("TakeTaxiNode", function(slot)
        if not ns.db.settings.debug then return end
        local src, dst = RouteNodes(slot)
        if src and dst and src.nodeID and dst.nodeID then
            ns.Print("route key %d-%d (%s > %s)", src.nodeID, dst.nodeID,
                tostring(src.name), tostring(dst.name))
        else
            ns.Print("route key unknown (a nodeID is missing): practice mode")
        end
    end)
end

ns.Listen("Ready", function()
    if ns.db.settings.debug then Hook() end
end)

ns.Command("debug", function(arg)
    local s = ns.db.settings
    if arg == "on" then s.debug = true
    elseif arg == "off" then s.debug = false
    else s.debug = not s.debug end
    if s.debug then Hook() end
    ns.Print("debug: %s (route key log at each flight, FPS line under the game)",
        s.debug and "on" or "off")
end, "on|off - log the route key at each flight and show the FPS")

ns.Command("fps", function(arg)
    if arg == "off" then
        if oldMaxFps then
            SetCVar("maxfps", oldMaxFps)
            ns.Print("maxfps back to %s", oldMaxFps)
            oldMaxFps = nil
        end
    elseif tonumber(arg) then
        oldMaxFps = oldMaxFps or GetCVar("maxfps")
        SetCVar("maxfps", arg)
        ns.Print("maxfps %s. Type /ff fps off to restore it.", arg)
    else
        ns.Print("Type /ff fps 30 to test low FPS, and /ff fps off to restore it.")
    end
end, "<n>|off - limit the frame rate to test the game at low FPS")
