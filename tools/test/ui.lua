-- Test for the add-on in the game (Init, Window, Debug) in plain Lua 5.1.
-- Usage: lua5.1 tools/test/ui.lua   (run from the repo root)
-- It stubs the WoW API with mock frames, loads the files in .toc order, runs /ff play,
-- runs the game loop at 30 and 144 FPS, and checks Space, combat, the position,
-- the saved data and the route key log.

local rawprint = io.write
local fails = 0
local function check(ok, msg)
    if not ok then fails = fails + 1 end
    rawprint((ok and "ok   " or "FAIL ") .. msg .. "\n")
end

-- ---------------------------------------------------------------- WoW API stubs
local printed = {}
print = function(msg) printed[#printed + 1] = tostring(msg) end
local function Printed(pattern)
    for i = #printed, 1, -1 do
        if printed[i]:find(pattern) then return true end
    end
    return false
end

local now = 1000
GetTime = function() return now end
GetFramerate = function() return 60 end
local combat = false
InCombatLockdown = function() return combat end
local shift = false
IsShiftKeyDown = function() return shift end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert = table.insert
UISpecialFrames = {}
SlashCmdList = {}
local cvars = { maxfps = "200" }
GetCVar = function(k) return cvars[k] end
SetCVar = function(k, v) cvars[k] = tostring(v) end
C_AddOns = nil
BackdropTemplateMixin = {}
-- Phase 2 and 3 APIs. This test has no guild and no flight (see tools/test/link.lua).
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
UnitOnTaxi = function() return false end
IsInGuild = function() return false end
GetGuildInfo = function() return nil end
UnitFullName = function() return "Joao", "Realm" end
UnitClass = function() return "Mage", "MAGE" end
GetNormalizedRealmName = function() return "Realm" end
time = os.time
C_ChatInfo = { SendAddonMessage = function() end, RegisterAddonMessagePrefix = function() end }
StaticPopupDialogs = {}
StaticPopup_Show = function() end
RAID_CLASS_COLORS = {}

-- Mock widgets. Unknown methods do nothing.
local noop = function() end
local methods = {}
local MT = { __index = function(_, k) return methods[k] or noop end }
local frames = {}
local function New(kind, name, parent)
    local o = setmetatable({ kind = kind, name = name, parent = parent, shown = true,
        scripts = {}, points = {}, keyboard = false, propagate = false, events = {} }, MT)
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
function methods:GetPoint() local p = self.points[1] or {}; return p[1], p[2], p[3], p[4], p[5] end
function methods:EnableKeyboard(on)
    if combat then error("EnableKeyboard in combat") end
    self.keyboard = on
end
function methods:SetPropagateKeyboardInput(on)
    if combat then error("SetPropagateKeyboardInput in combat") end
    self.propagate = on
end
function methods:CreateTexture() return New("Texture", nil, self) end
function methods:CreateFontString() return New("FontString", nil, self) end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:StopMovingOrSizing()
    self.points = { { "TOPLEFT", nil, "TOPLEFT", 120, -80 } }
end

CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
UIParent = New("Frame", "UIParent")

local function Event(name, ...)
    for _, f in ipairs(frames) do
        if f.events[name] and f.scripts.OnEvent then f.scripts.OnEvent(f, name, ...) end
    end
end

-- Taxi API for the route key log.
local hooks = {}
hooksecurefunc = function(name, fn)
    hooks[name] = hooks[name] or {}
    table.insert(hooks[name], fn)
end
local function CallHook(name, ...)
    for _, fn in ipairs(hooks[name] or {}) do fn(...) end
end
TakeTaxiNode = noop
GetTaxiMapID = function() return 1415 end
C_TaxiMap = { GetAllTaxiNodes = function()
    return { { nodeID = 4, slotIndex = 1, name = "Sentinel Hill" },
        { nodeID = 2, slotIndex = 2, name = "Stormwind" } }
end }
TaxiNodeGetType = function(i) return i == 1 and "CURRENT" or "REACHABLE" end

-- ---------------------------------------------------------------- load in .toc order
local ns = {}
local function LoadToc()
    for line in io.lines("FlappyFlight/FlappyFlight.toc") do
        if line ~= "" and not line:find("^#") then
            local path = "FlappyFlight/" .. line:gsub("\\", "/")
            assert(loadfile(path))("FlappyFlight", ns)
        end
    end
end
LoadToc()
Event("ADDON_LOADED", "OtherAddon")
check(ns.db == nil, "other ADDON_LOADED does nothing")
Event("ADDON_LOADED", "FlappyFlight")
check(type(FlappyFlightDB) == "table" and FlappyFlightDB.version == 1, "saved data is made")
check(FlappyFlightDB.settings.spaceToFlap == true, "Space to flap is on by default")
check(ns.version == "dev", "dev copy has version dev")

local function Slash(msg) SlashCmdList.FLAPPYFLIGHT(msg) end

-- ---------------------------------------------------------------- nothing before /ff play
check(ns.Window.Frame() == nil, "no window before /ff play (no CPU, no memory)")
Slash("")
check(Printed("/ff play"), "/ff with no command shows the help")

-- ---------------------------------------------------------------- /ff play
Slash("play")
local frame, field = ns.Window.Frame()
check(frame and frame:IsShown(), "/ff play opens the window")
check(frame:GetScript("OnUpdate") ~= nil, "game loop runs while the window shows")
check(frame.keyboard == true and frame.propagate == true, "keyboard on, all keys go to the game")
local p = frame.points[1]
check(p and p[1] == "CENTER" and p[4] == 0 and p[5] == 0, "window is in the center of the screen")
check(UISpecialFrames[1] == "FlappyFlightFrame", "Escape closes the window")
check(ns.Window.Game().state == "ready", "run waits for the first flap")

-- Run the loop like the client: OnUpdate with the frame time. A bot clicks.
local function Run(fps, seconds)
    local g = ns.Window.Game()
    local c = g.c
    local onUpdate = frame:GetScript("OnUpdate")
    for _ = 1, math.floor(seconds * fps) do
        now = now + 1 / fps
        onUpdate(frame, 1 / fps)
        g = ns.Window.Game()
        if g.state ~= "play" then break end
        local target
        for _, pp in ipairs(g.pipes) do
            if pp.wx + c.pipeW > c.birdX + g.scroll then target = pp.gapY; break end
        end
        if g.y < (target or 140) - 18 and g.vy < 0 then field:GetScript("OnMouseDown")(field, "LeftButton") end
    end
    return ns.Window.Game()
end

local ended = {}
ns.Listen("RunEnded", function(g, o) ended[#ended + 1] = { score = g.score, practice = o.practice } end)

for _, fps in ipairs({ 30, 144 }) do
    Slash("play")
    field:GetScript("OnMouseDown")(field, "LeftButton")
    check(ns.Window.Game().state == "play", fps .. " FPS: a click starts the run")
    local g = Run(fps, 600)
    check(g.state == "dead", fps .. " FPS: the run ends at a crash")
    check(g.score > 0, ("%d FPS: the bot passed %d pipes"):format(fps, g.score))
end
check(#ended == 2 and ended[1].practice, "RunEnded fires once for each run, as practice")
local best = math.max(ended[1].score, ended[2].score)
check(FlappyFlightDB.practiceBest == best, "practice best is saved")

-- A long frame (hitch) runs at most 0.25 s of steps.
Slash("play")
local g = ns.Window.Game()
ns.Window.Press()
frame:GetScript("OnUpdate")(frame, 5)
check(g.steps <= 15, "a 5 s hitch runs at most 15 steps")

-- Click right after a crash does not start a new run. A later click does.
local seed = g.seed
while g.state == "play" do now = now + 0.1; frame:GetScript("OnUpdate")(frame, 0.1) end
field:GetScript("OnMouseDown")(field, "LeftButton")
check(ns.Window.Game() == g, "click in the first 0.5 s after a crash does nothing")
now = now + 1
field:GetScript("OnMouseDown")(field, "LeftButton")
check(ns.Window.Game() ~= g and ns.Window.Game().seed ~= seed, "later click starts a new random course")

-- ---------------------------------------------------------------- Space
local onKeyDown, onKeyUp = frame:GetScript("OnKeyDown"), frame:GetScript("OnKeyUp")
Slash("play")
onKeyDown(frame, "SPACE")
check(frame.propagate == false and ns.Window.Game().state == "play", "Space flaps and stays in the window")
onKeyUp(frame, "SPACE")
check(frame.propagate == true, "Space up gives the keyboard back")
onKeyDown(frame, "M")
check(frame.propagate == true, "other keys go to the game")

-- Combat: never change the keyboard in combat.
onKeyDown(frame, "SPACE")
Event("PLAYER_REGEN_DISABLED")
check(frame.propagate == true, "combat start gives all keys back")
combat = true
local ok = pcall(onKeyDown, frame, "SPACE")
check(ok and frame.propagate == true, "Space in combat does not change the keyboard")
ok = pcall(onKeyUp, frame, "SPACE")
check(ok, "Space up in combat does not change the keyboard")
ok = pcall(Slash, "space off")
check(ok, "/ff space off in combat does not change the keyboard")
combat = false
Event("PLAYER_REGEN_ENABLED")
check(frame.keyboard == false, "after combat the setting is applied")
onKeyDown(frame, "SPACE")
check(frame.propagate == true, "Space to flap off: Space goes to the game")
Slash("space on")
check(frame.keyboard == true and FlappyFlightDB.settings.spaceToFlap, "/ff space on")

-- ---------------------------------------------------------------- hide and position
frame:Hide()
check(frame:GetScript("OnUpdate") == nil, "no game loop when the window is hidden")
Slash("play")
shift = true
frame:GetScript("OnDragStart")(frame)
frame:GetScript("OnDragStop")(frame)
shift = false
local pos = FlappyFlightDB.settings.pos
check(pos and pos[1] == "TOPLEFT" and pos[2] == 120, "shift-drag saves the position")
Slash("reset")
check(FlappyFlightDB.settings.pos == nil and frame.points[1][1] == "CENTER", "/ff reset centers the window")

-- Landing: Stop ends the run with its score.
Slash("play")
ns.Window.Press()
local n = #ended
ns.Window.Stop()
check(ns.Window.Game().state == "over" and #ended == n + 1, "Stop ends the run and fires RunEnded")

-- ---------------------------------------------------------------- debug
check(#hooks.TakeTaxiNode == 1, "only the flight hook when debug is off")
Slash("debug on")
check(#hooks.TakeTaxiNode == 2, "/ff debug on adds the log hook")
CallHook("TakeTaxiNode", 2)
check(Printed("route key 4%-2 %(Sentinel Hill > Stormwind%)"), "debug logs the route key 4-2")
Slash("fps 30")
check(cvars.maxfps == "30", "/ff fps 30 limits the frame rate")
Slash("fps off")
check(cvars.maxfps == "200", "/ff fps off restores the frame rate")
Slash("debug off")
local before = #printed
CallHook("TakeTaxiNode", 2)
check(#printed == before, "debug off: the hook logs nothing")

-- ---------------------------------------------------------------- /reload
local saved = FlappyFlightDB
frames = {}
UISpecialFrames = {}
ns = {}
FlappyFlightDB = saved
LoadToc()
Event("ADDON_LOADED", "FlappyFlight")
check(FlappyFlightDB.practiceBest == best and FlappyFlightDB.settings.spaceToFlap, "saved data stays after /reload")

-- Bad saved data is replaced.
FlappyFlightDB = "bad"
frames = {}
ns = {}
LoadToc()
Event("ADDON_LOADED", "FlappyFlight")
check(type(FlappyFlightDB) == "table" and FlappyFlightDB.practiceBest == 0, "bad saved data is replaced")

rawprint(fails == 0 and "all checks passed\n" or (fails .. " checks failed\n"))
os.exit(fails == 0 and 0 or 1)
