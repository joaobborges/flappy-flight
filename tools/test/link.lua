-- Test for phase 2 (flight link) and phase 3 (guild sync, leaderboard panel) in plain Lua 5.1.
-- Usage: lua5.1 tools/test/link.lua   (run from the repo root)
-- It stubs the WoW API (taxi, guild, addon messages, timers), loads the files in .toc order
-- and checks the rules of tickets #4 (flight detection), #9 (sanity limit),
-- #12 (share scores) and #13 (leaderboard panel).

local rawprint = io.write
local fails = 0
local function check(ok, msg)
    if not ok then fails = fails + 1 end
    rawprint((ok and "ok   " or "FAIL ") .. msg .. "\n")
end

-- ---------------------------------------------------------------- clock and timers
local now = 1000
GetTime = function() return now end
local clock = 1765300000
time = function() return clock end
local timers = {}
C_Timer = {
    After = function(s, fn) timers[#timers + 1] = { at = now + s, fn = fn } end,
    NewTicker = function(s, fn)
        local t = { at = now + s, every = s, fn = fn }
        function t:Cancel() self.cancelled = true end
        timers[#timers + 1] = t
        return t
    end,
}
-- Move the clock forward in small steps and run the timers that are due.
local function Advance(seconds)
    local stop = now + seconds
    while true do
        local nextT
        for _, t in ipairs(timers) do
            if not t.cancelled and t.at <= stop and (not nextT or t.at < nextT.at) then nextT = t end
        end
        if not nextT then break end
        now = nextT.at
        if nextT.every then nextT.at = now + nextT.every else nextT.cancelled = true end
        nextT.fn()
    end
    now = stop
end
math.random = function() return 0.5 end

-- ---------------------------------------------------------------- WoW API stubs
local printed = {}
print = function(msg) printed[#printed + 1] = tostring(msg) end
local function Printed(pattern)
    for i = #printed, 1, -1 do
        if printed[i]:find(pattern) then return true end
    end
    return false
end

GetFramerate = function() return 60 end
InCombatLockdown = function() return false end
IsShiftKeyDown = function() return false end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert = table.insert
UISpecialFrames = {}
SlashCmdList = {}
GetCVar = function() return "200" end
SetCVar = function() end
BackdropTemplateMixin = {}
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }

UnitFullName = function() return "Joao", "Realm" end
UnitClass = function() return "Mage", "MAGE" end
GetNormalizedRealmName = function() return "Realm" end
local inGuild = true
IsInGuild = function() return inGuild end
GetGuildInfo = function() if inGuild then return "Gryphons", "Member", 3, nil end end
local rosterList = {}
GetNumGuildMembers = function() return #rosterList end
GetGuildRosterInfo = function(i)
    local m = rosterList[i]
    return m[1], nil, nil, nil, nil, nil, nil, nil, m[2], nil, m[3]
end
local rosterAsked = 0
C_GuildInfo = { GuildRoster = function() rosterAsked = rosterAsked + 1 end }

local sent = {}
C_ChatInfo = {
    SendAddonMessage = function(prefix, text, channel)
        sent[#sent + 1] = { prefix = prefix, text = text, channel = channel }
        return 0
    end,
    RegisterAddonMessagePrefix = function(p) C_ChatInfo.prefix = p end,
}
local function Sent(pattern)
    local n = 0
    for _, m in ipairs(sent) do if m.text:find(pattern) then n = n + 1 end end
    return n
end

local popups = {}
StaticPopupDialogs = {}
StaticPopup_Show = function(name) popups[#popups + 1] = name end

-- Mock widgets. Unknown methods do nothing.
local noop = function() end
local methods = {}
local MT = { __index = function(_, k) return methods[k] or noop end }
local frames = {}
local function New(kind, name, parent)
    local o = setmetatable({ kind = kind, name = name, parent = parent, shown = true,
        scripts = {}, points = {}, events = {} }, MT)
    frames[#frames + 1] = o
    return o
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:GetScript(k) return self.scripts[k] end
function methods:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:IsShown() return self.shown end
function methods:SetText(t) self.text = t end
function methods:GetText() return self.text end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:CreateTexture() return New("Texture", nil, self) end
function methods:CreateFontString() return New("FontString", nil, self) end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:CreateActor() return New("Actor", nil, self) end
function methods:GetFrameLevel() return 1 end
UnitFactionGroup = function() return "Alliance" end
CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
UIParent = New("Frame", "UIParent")

local function Event(name, ...)
    for _, f in ipairs(frames) do
        if f.events[name] and f.scripts.OnEvent then f.scripts.OnEvent(f, name, ...) end
    end
end

-- Taxi: Sentinel Hill (node 4, CURRENT) to Stormwind (node 2).
local hooks = {}
hooksecurefunc = function(name, fn)
    hooks[name] = hooks[name] or {}
    table.insert(hooks[name], fn)
end
local function TakeTaxi(slot) for _, fn in ipairs(hooks.TakeTaxiNode or {}) do fn(slot) end end
TakeTaxiNode = noop
GetTaxiMapID = function() return 1415 end
local nodes = { { nodeID = 4, slotIndex = 1, name = "Sentinel Hill" },
    { nodeID = 2, slotIndex = 2, name = "Stormwind" } }
C_TaxiMap = { GetAllTaxiNodes = function() return nodes end }
TaxiNodeGetType = function(i) return i == 1 and "CURRENT" or "REACHABLE" end
local onTaxi = false
UnitOnTaxi = function() return onTaxi end

-- ---------------------------------------------------------------- load in .toc order
local ns
local function Load()
    ns = {}
    frames = { UIParent }
    timers = {}
    UISpecialFrames = {}
    for line in io.lines("Updraft/Updraft.toc") do
        if line ~= "" and not line:find("^#") then
            assert(loadfile("Updraft/" .. line:gsub("\\", "/")))("Updraft", ns)
        end
    end
    Event("ADDON_LOADED", "Updraft")
    Event("PLAYER_ENTERING_WORLD", true, false)
end
local function Slash(msg) SlashCmdList.UPDRAFT(msg) end
local function Msg(text, sender) Event("CHAT_MSG_ADDON", "Updraft", text, "GUILD", sender) end

Load()
local Scores, Sync, Board, Window = ns.Scores, ns.Sync, ns.Board, ns.Window
local CV = ns.Sim.COURSE_VERSION

-- ---------------------------------------------------------------- share prompt (ticket #12)
check(UpdraftDB.settings.share == nil, "share scores has no default")
check(C_ChatInfo.prefix == "Updraft", "the addon message prefix is registered")
Advance(60)
check(popups[1] == "UPDRAFT_SHARE", "a Yes/No window asks at the first login")
check(#sent == 0, "nothing is sent before the answer")

-- ---------------------------------------------------------------- flight (ticket #4)
TakeTaxi(2)
check(ns.Flight.State() == "pending" and not Window.IsShown(), "the hook alone opens nothing")
Advance(1)
onTaxi = true
Event("PLAYER_CONTROL_LOST")
local f = ns.Flight.Current()
check(f and f.route == "4-2", "PLAYER_CONTROL_LOST starts the flight with route key 4-2")
check(UpdraftDB.routeNames["4-2"] == "Sentinel Hill > Stormwind", "the route name is saved")
check(UpdraftCharDB.flight and UpdraftCharDB.flight.route == "4-2", "the current flight is saved")
check(Window.IsShown() and Window.Route() == "4-2", "the game opens at takeoff in route mode")
check(Window.Game().seed == ns.Sim.RouteSeed("4-2"), "the route key gives the course seed")
check(Board.IsShown(), "the leaderboard side panel opens with the game")
local bp = Board.Frame().points[1]
check(bp and bp[1] == "TOPLEFT" and bp[3] == "TOPRIGHT", "the panel is attached to the right of the window")

-- Play a run: 7 pipes.
Window.Press()
Window.Game().score = 7
Window.Game().state = "play"
Window.Stop()
check(Scores.MyBest("4-2").score == 7 and Scores.MyBest("4-2").cv == CV, "a new best is saved for the route")
check(#sent == 0, "share not answered: no Record message")

-- Landing 82 s after the start.
Advance(82)
Event("PLAYER_CONTROL_GAINED")
check(ns.Flight.State() == "flying", "control back while UnitOnTaxi is true: still flying")
onTaxi = false
Advance(0.5)
check(ns.Flight.State() == "idle", "UnitOnTaxi false in 2 s: the flight ended")
check(UpdraftDB.flightTimes["4-2"] == 82, "the flight time is measured (82 s)")
check(UpdraftCharDB.flight == nil, "the saved flight is cleared at the landing")
check(Window.IsShown() and Window.Game().state ~= "play", "the run stops at the landing")
Advance(6)
check(not Window.IsShown() and not Board.IsShown(), "the window and the panel close after the landing")

-- Cancel: no PLAYER_CONTROL_LOST in 10 s.
TakeTaxi(2)
Advance(11)
check(ns.Flight.State() == "idle" and not Window.IsShown(), "cancel or no money: nothing opens")

-- Backup start: the UnitOnTaxi poll. End: no PLAYER_CONTROL_GAINED, the poll ends it.
TakeTaxi(2)
Advance(2)
onTaxi = true
Advance(0.5)
check(ns.Flight.State() == "flying", "the UnitOnTaxi poll starts the flight (backup)")
Advance(5)
onTaxi = false
Advance(0.5)
check(ns.Flight.State() == "idle", "the poll ends the flight when the event does not come")
check(UpdraftDB.flightTimes["4-2"] == 82, "a 6 s flight is not measured; the longest time stays")
Advance(6)

-- Unknown nodeID: practice mode.
nodes[1].nodeID = nil
TakeTaxi(2)
onTaxi = true
Event("PLAYER_CONTROL_LOST")
check(Window.IsShown() and Window.Route() == nil, "a missing nodeID gives practice mode")
onTaxi = false
Event("PLAYER_CONTROL_GAINED")
nodes[1].nodeID = 4
Advance(6)

-- /reload in a flight: restore the saved flight, not measured.
TakeTaxi(2)
onTaxi = true
Event("PLAYER_CONTROL_LOST")
Load()
Scores, Sync, Board, Window = ns.Scores, ns.Sync, ns.Board, ns.Window
check(ns.Flight.Current() and ns.Flight.Current().restored, "after /reload the flight is restored")
check(Window.IsShown() and Window.Route() == "4-2", "after /reload the game opens again")
Advance(300)
onTaxi = false
Event("PLAYER_CONTROL_GAINED")
check(UpdraftDB.flightTimes["4-2"] == 82, "a restored flight is not measured")
Advance(6)

-- Logout on the ground after a flight: nothing to restore.
UpdraftCharDB.flight = { route = "4-2", startedAt = clock }
Load()
Scores, Sync, Board, Window = ns.Scores, ns.Sync, ns.Board, ns.Window
check(ns.Flight.Current() == nil and UpdraftCharDB.flight == nil, "not on a taxi: the old flight is cleared")

-- ---------------------------------------------------------------- share on (ticket #12)
sent = {}
Slash("share on")
check(UpdraftDB.settings.share == true, "/ff share on")
Advance(5)
check(Sent("^H|1|dev$") == 1, "turning sharing on sends Hello")
check(Sent("^B|1|" .. CV .. "|MAGE|4%-2,7," .. clock .. "$") == 1, "turning sharing on sends all old bests in one Batch")

-- New best while sharing: one Record.
sent = {}
Window.Open({ title = "x", route = "4-2", seed = 1, best = 7 })
Window.Press()
Window.Game().score = 9
Window.Stop()
Advance(2)
check(Sent("^R|1|" .. CV .. "|4%-2|9|" .. clock .. "|MAGE$") == 1, "a new best sends one Record")
Window.Close()

-- Batch messages are 255 bytes or less.
local many = {}
for i = 1, 60 do many[i] = { route = (100 + i) .. "-" .. (200 + i), score = 999, ts = clock } end
local msgs = Sync.BatchMessages(many, "MAGE")
local okLen, count = true, 0
for _, m in ipairs(msgs) do
    if #m > 255 then okLen = false end
    for _ in m:gmatch("%d+%-%d+,") do count = count + 1 end
end
check(okLen and #msgs > 1 and count == 60, ("60 routes go in %d messages of 255 bytes or less"):format(#msgs))

-- ---------------------------------------------------------------- receive
printed = {}
Msg(("R|1|%d|4-2|12|%d|WARRIOR"):format(CV, clock - 50), "Zelda-Realm")
local g = Scores.Guild()
check(g["4-2"]["Zelda-Realm"].score == 12, "a Record from a member is stored")
check(Printed("Zelda beat your best on Sentinel Hill > Stormwind: 12"), "record alert when a member beats your best")
printed = {}
Msg(("R|1|%d|4-2|13|%d|WARRIOR"):format(CV, clock), "Zelda-Realm")
check(g["4-2"]["Zelda-Realm"].score == 13 and not Printed("beat your best"), "no second alert for the same member")
Msg(("R|1|%d|4-2|10|%d|WARRIOR"):format(CV, clock), "Zelda-Realm")
check(g["4-2"]["Zelda-Realm"].score == 13, "a lower score does not replace the record")
Msg(("R|1|%d|4-2|50|%d|MAGE"):format(CV, clock), "Joao-Realm")
check(g["4-2"]["Joao-Realm"] == nil, "own messages are ignored")
Msg(("R|1|%d|4-2|50|%d|MAGE"):format(CV + 1, clock), "Porco-Realm")
check(g["4-2"]["Porco-Realm"] == nil, "another course version is ignored")
Msg(("R|2|%d|4-2|50|%d|MAGE"):format(CV, clock), "Porco-Realm")
check(g["4-2"]["Porco-Realm"] == nil, "an unknown protocol version is ignored")
Msg("R|1|" .. CV .. "|bad|50|1|MAGE", "Porco-Realm")
check(g.bad == nil, "a bad route key is ignored")
Msg(("B|1|%d|WARRIOR|4-2,9,%d;2-4,5,%d"):format(CV, clock - 100, clock), "Porco")
check(g["4-2"]["Porco-Realm"].score == 9 and g["2-4"]["Porco-Realm"].score == 5,
    "a Batch is stored (sender without realm gets the realm)")
Msg(("R|1|%d|4-2|9|%d|WARRIOR"):format(CV, clock - 200), "Tiago-Realm")

-- ---------------------------------------------------------------- ranking (ticket #13)
local rows = Scores.Rows("4-2")
check(rows[1].name == "Zelda" and rows[1].rank == 1, "the highest score is first")
check(rows[2].name == "Tiago" and rows[3].name == "Porco" and rows[4].name == "Joao",
    "equal scores: the earlier time is first")
check(rows[2].rank == 2 and rows[3].rank == 2 and rows[4].rank == 2, "equal scores get the same rank")
check(rows[4].me and not rows[4].notShared, "own row is shared")

-- Sanity limit: the reverse route has no measure, so it uses the 15-minute default...
Msg(("R|1|%d|4-2|81|%d|WARRIOR"):format(CV, clock), "Cheat-Realm")
local seen = false
for _, r in ipairs(Scores.Rows("4-2")) do if r.name == "Cheat" then seen = true end end
check(not seen and g["4-2"]["Cheat-Realm"], "a record above the limit (82 s: 80) is kept but hidden")
UpdraftDB.flightTimes["4-2"] = nil
seen = false
for _, r in ipairs(Scores.Rows("4-2")) do if r.name == "Cheat" then seen = true end end
check(seen, "the hidden record shows when the limit changes")
UpdraftDB.flightTimes["4-2"] = 82
check(Scores.Limit("2-4") == ns.Sim.Limit(82), "the reverse route uses the measured time")

-- Roster: offline grey, clean-up of players who left.
rosterList = { { "Zelda-Realm", true, "WARRIOR" }, { "Tiago-Realm", false, "WARRIOR" },
    { "Joao-Realm", true, "MAGE" }, { "Porco-Realm", true, "WARRIOR" } }
Event("GUILD_ROSTER_UPDATE")
check(g["4-2"]["Cheat-Realm"] == nil, "records of players not in the guild are removed")
rows = Scores.Rows("4-2")
check(rows[1].online and not rows[2].online, "the roster gives the online state")

-- Remove message.
Msg("X|1", "Porco-Realm")
check(g["4-2"]["Porco-Realm"] == nil and g["2-4"] == nil, "Remove deletes all records of the sender")

-- Hello from a member: one batch reply, at most one each minute.
Advance(61)
sent = {}
Msg("H|1|1.2.0", "Zelda-Realm")
Msg("H|1|1.2.0", "Tiago-Realm")
Advance(25)
check(Sent("^B|") == 1, "Hello from members gives one Batch reply")
Msg("H|1|1.2.0", "Porco-Realm")
Advance(25)
check(Sent("^B|") == 1, "no second Batch in the same minute")
check(Sync.versions["Zelda-Realm"] == "1.2.0", "Hello saves the version of the member")
check(Sync.Newer("1.10.0", "1.9.2") and not Sync.Newer("1.0", "1.0.0"), "version compare")

-- ---------------------------------------------------------------- panel (ticket #13)
for i = 1, 12 do
    Msg(("R|1|%d|4-2|%d|%d|WARRIOR"):format(CV, 20 + i, clock), "M" .. i .. "-Realm")
end
Slash("board")
check(Board.IsShown() and not Window.IsShown(), "/ff board opens the panel alone")
check(Board.Selected() == "4-2", "the panel shows the last route first")
check(Scores.Routes()[1] == "4-2", "the route list starts with the last route")
local function Texts()
    local t = {}
    for _, fr in ipairs(frames) do
        if fr.kind == "FontString" and fr.text and fr.parent == Board.Frame() then t[#t + 1] = fr.text end
    end
    return table.concat(t, "\n")
end
local txt = Texts()
check(txt:find("M12") and txt:find("|cffffd100%d+%."), "the panel shows the top 10 and your own row below a line")
check(txt:find("|cff808080Tiago") == nil, "Tiago is not in the top 10")
Slash("board")
check(not Board.IsShown(), "/ff board again hides the panel")

-- Close button with the game: the add-on remembers.
Slash("play")
check(Board.IsShown(), "/ff play opens the game and the panel")
Board.Close(true)
check(UpdraftDB.settings.board == false, "the close button is remembered")
Window.Close()
Slash("play")
check(not Board.IsShown(), "the next game opens without the panel")
ns.Fire("BoardToggled")
check(Board.IsShown() and UpdraftDB.settings.board == true, "the Leaderboard button opens it again")
Window.Close()
check(not Board.IsShown(), "the panel closes with the game window")

-- Own row "(not shared)" and Remove when sharing is turned off.
sent = {}
Slash("share off")
Advance(2)
check(Sent("^X|1$") == 1, "turning sharing off sends one Remove")
rows = Scores.Rows("4-2")
local mine
for _, r in ipairs(rows) do if r.me then mine = r end end
check(mine and mine.notShared, "own row is marked (not shared)")
sent = {}
Window.Open({ title = "x", route = "4-2", seed = 1, best = 9 })
Window.Press()
Window.Game().score = 40
Window.Stop()
Advance(2)
check(#sent == 0, "sharing off: a new best sends nothing")
Msg(("R|1|%d|5-6|3|%d|WARRIOR"):format(CV, clock), "Zelda-Realm")
check(g["5-6"]["Zelda-Realm"], "sharing off: guild scores are still received")
Window.Close()

-- ChatThrottleLib: used when loaded; a lost message is sent again.
Slash("share on")
sent = {}
local ctlCalls = {}
ChatThrottleLib = { SendAddonMessage = function(_, prio, prefix, text, chan, _, queue, cb)
    ctlCalls[#ctlCalls + 1] = { prio = prio, prefix = prefix, text = text, chan = chan, queue = queue }
    cb(nil, #ctlCalls > 1) -- the first send fails
end }
Sync.Send("R|1|test")
check(#ctlCalls == 1 and ctlCalls[1].chan == "GUILD" and ctlCalls[1].prefix == "Updraft",
    "ChatThrottleLib sends to GUILD")
Advance(31)
check(#ctlCalls == 2 and ctlCalls[2].text == "R|1|test", "a lost message is sent again")
ChatThrottleLib = nil

-- Reset my scores.
Slash("resetscores yes")
check(next(UpdraftCharDB.bests) == nil, "/ff resetscores yes deletes own scores")

-- Not in a guild: send nothing.
inGuild = false
sent = {}
Sync.SendBatch()
Advance(5)
check(#sent == 0, "not in a guild: nothing is sent")

rawprint(fails == 0 and "all checks passed\n" or (fails .. " checks failed\n"))
os.exit(fails == 0 and 0 or 1)
