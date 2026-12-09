-- Flight link (phase 2): flight detection, route key, and the game on takeoff.
-- Design: ticket #4 "Choose the final flight-detection design".
--  Start: PLAYER_CONTROL_LOST in 10 s after the TakeTaxiNode hook. Backup: UnitOnTaxi poll.
--  Route key: source nodeID (CURRENT node) and destination nodeID, read in the hook.
--  End: PLAYER_CONTROL_GAINED, if the poll shows UnitOnTaxi false in the next 2 s.
--       If the event does not come, the first poll with UnitOnTaxi false is the end.
--  /reload in a flight: the saved flight is restored. That flight is not measured.

local _, ns = ...
local Scores = ns.Scores

local Flight = {}
ns.Flight = Flight

local START_TIMEOUT = 10 -- seconds from the hook to the start (cancel or no money)
local END_CHECK = 2      -- seconds after PLAYER_CONTROL_GAINED to see UnitOnTaxi false
local POLL = 0.5         -- seconds between UnitOnTaxi checks
local CLOSE_DELAY = 5    -- seconds the window stays open after the landing

local state = "idle"     -- idle, pending, flying
local pending, flight
local ticker

------------------------------------------------------------------------ taxi map
local function TaxiMapID()
    local id = GetTaxiMapID and GetTaxiMapID()
    if (not id or id == 0) and FlightMapFrame and FlightMapFrame.GetMapID then
        id = FlightMapFrame:GetMapID()
    end
    if (not id or id == 0) and C_Map and C_Map.GetBestMapForUnit then
        id = C_Map.GetBestMapForUnit("player")
    end
    return id
end

-- Returns the source and destination nodes of a flight to slot, or nil.
-- For a flight with stops, the slot is already the last node (ticket #4).
function Flight.RouteNodes(slot)
    local mapID = TaxiMapID()
    if not (mapID and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
    if not ok or type(nodes) ~= "table" then return end
    local src, dst
    for _, n in ipairs(nodes) do
        if n.slotIndex == slot then dst = n end
        if n.slotIndex and TaxiNodeGetType(n.slotIndex) == "CURRENT" then src = n end
    end
    return src, dst
end
ns.RouteNodes = Flight.RouteNodes

------------------------------------------------------------------------ poll
local function StopPoll()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local Poll -- forward

local function StartPoll()
    if not ticker then ticker = C_Timer.NewTicker(POLL, function() Poll() end) end
end

------------------------------------------------------------------------ start and end
local function Start(info, measured, restored)
    pending = nil
    state = "flying"
    flight = {
        route = info.route, name = info.name, start = GetTime(),
        measured = measured, restored = restored, seenTaxi = UnitOnTaxi("player") and true or false,
    }
    if not restored then
        ns.char.flight = { route = info.route, name = info.name, startedAt = time() }
    end
    if info.route then ns.db.lastRoute = info.route end
    StartPoll()
    ns.Fire("FlightStarted", flight)
end

local function End(at)
    local f = flight
    state, flight = "idle", nil
    ns.char.flight = nil
    StopPoll()
    if not f then return end
    local seconds = at - f.start
    f.seconds = seconds
    if f.route and f.measured and not f.restored then
        Scores.AddFlightTime(f.route, seconds)
    end
    ns.Fire("FlightEnded", f, seconds)
end

function Poll()
    local now = GetTime()
    local onTaxi = UnitOnTaxi("player")
    if state == "pending" then
        if onTaxi then
            Start(pending, true)
        elseif now - pending.hookAt > START_TIMEOUT then
            state, pending = "idle", nil -- cancel or no money: open nothing
            StopPoll()
        end
    elseif state == "flying" then
        if onTaxi then
            flight.seenTaxi = true
            if flight.gainedAt and now - flight.gainedAt > END_CHECK then
                flight.gainedAt = nil -- control came back, but we still fly
            end
        elseif flight.gainedAt then
            End(flight.gainedAt)
        elseif flight.seenTaxi then
            End(now) -- PLAYER_CONTROL_GAINED did not come
        end
    else
        StopPoll()
    end
end

------------------------------------------------------------------------ events
local function OnTakeTaxiNode(slot)
    local src, dst = Flight.RouteNodes(slot)
    local info = { hookAt = GetTime() }
    if src and dst and src.nodeID and dst.nodeID then
        info.route = src.nodeID .. "-" .. dst.nodeID
        Scores.SetRouteName(info.route, src.name, dst.name)
        info.name = Scores.RouteName(info.route)
    end
    pending = info
    state = "pending"
    StartPoll()
end

ns.On("PLAYER_CONTROL_LOST", function()
    if state == "pending" and GetTime() - pending.hookAt <= START_TIMEOUT then
        Start(pending, true)
    end
end)

ns.On("PLAYER_CONTROL_GAINED", function()
    if state == "flying" then
        flight.gainedAt = GetTime()
        Poll() -- often UnitOnTaxi is false now: end at once
    end
end)

-- After a /reload in a flight, restore the saved flight (ticket #4, item 7).
local entered = false
ns.On("PLAYER_ENTERING_WORLD", function()
    if entered then return end
    entered = true
    local saved = ns.char.flight
    if not saved then return end
    if UnitOnTaxi("player") and (saved.route == nil or Scores.ValidRoute(saved.route)) then
        Start({ route = saved.route, name = saved.name }, false, true)
    else
        ns.char.flight = nil -- no saved flight agrees: do nothing
    end
end)

ns.Listen("Ready", function()
    if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", OnTakeTaxiNode) end
end)

------------------------------------------------------------------------ game link
function Flight.Current() return flight end
function Flight.State() return state end

-- Open the game for the current flight. A flight with no route key is practice.
function Flight.OpenGame()
    local f = flight
    if not f then return false end
    if f.route then
        local best = Scores.MyBest(f.route)
        ns.Window.Open({
            title = f.name or Scores.RouteName(f.route), route = f.route,
            seed = ns.Sim.RouteSeed(f.route), best = best and best.score or 0,
        })
    else
        ns.Window.Open({ title = "Practice (unknown route)", practice = true })
    end
    return true
end

ns.Listen("FlightStarted", function()
    if ns.db.settings.autoOpen then
        Flight.OpenGame()
    else
        ns.Print("Flight started. Type /ff play to play this route.")
    end
end)

ns.Listen("FlightEnded", function(f)
    local w = ns.Window
    if not w.IsShown() then return end
    w.Stop()
    local opened = w.OpenedAt()
    ns.After(CLOSE_DELAY, function()
        -- Close only if the player did not open a new game after the landing.
        if w.OpenedAt() == opened and not Flight.Current() then w.Close() end
    end)
    if f.route then ns.Print("Landed. Your best on this route: %d.", (Scores.MyBest(f.route) or { score = 0 }).score) end
end)

-- A run on a route ended: store a new personal best.
ns.Listen("RunEnded", function(game, opts)
    if opts and opts.route then Scores.RunEnded(opts.route, game.score) end
end)
