-- Updraft: add-on start, saved data, events, callbacks and the /ff command.
-- Rules (docs/plan.md): one global table for saved data, all other names are local,
-- no work when you do not play.

local addonName, ns = ...

ns.version = C_AddOns and C_AddOns.GetAddOnMetadata
    and C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"
-- The packager replaces @project-version@. A dev copy has no version.
if not ns.version or ns.version:find("^@") then ns.version = "dev" end

local DB_VERSION = 1

local function Table(v) return type(v) == "table" and v or {} end

-- Default settings. A new setting gets its default value at the next login.
-- "share" has no default: a Yes/No window asks at the first login (ticket #12).
ns.DEFAULTS = {
    spaceToFlap = true, -- Space flaps while the game window shows (ticket #4)
    debug = false,      -- route key log and FPS line (/ff debug)
    autoOpen = true,    -- open the game window at takeoff
    alerts = true,      -- chat line when a guild member beats your best (D14)
    board = true,       -- leaderboard side panel open with the game (ticket #13)
}

function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    print(("|cff66ccffUpdraft|r %s"):format(msg))
end

-- One event frame for the add-on. Modules add handlers with ns.On(event, fn).
local handlers = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do list[i](event, ...) end
end)

function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        frame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

-- Callbacks between modules: ns.Listen("RunEnded", fn), ns.Fire("RunEnded", ...).
local listeners = {}
function ns.Listen(name, fn)
    listeners[name] = listeners[name] or {}
    local list = listeners[name]
    list[#list + 1] = fn
end

function ns.Fire(name, ...)
    local list = listeners[name]
    if not list then return end
    for i = 1, #list do list[i](...) end
end

-- Slash commands. Modules add a command with ns.Command("play", fn, "help text").
local commands, order = {}, {}
function ns.Command(name, fn, help)
    if not commands[name] then order[#order + 1] = name end
    commands[name] = { fn = fn, help = help }
end

local function Help()
    ns.Print("version %s. Commands:", ns.version)
    for _, name in ipairs(order) do
        local c = commands[name]
        if c.help then print(("  /ff %s - %s"):format(name, c.help)) end
    end
end

SLASH_UPDRAFT1 = "/ff"
SLASH_UPDRAFT2 = "/updraft" -- long command, if another add-on also uses /ff (ticket #18)
SlashCmdList.UPDRAFT = function(msg)
    msg = strtrim(msg or ""):lower()
    local name, rest = msg:match("^(%S+)%s*(.-)$")
    local c = name and commands[name]
    if c then c.fn(rest or "") else Help() end
end

-- Saved data. ns.db is ready before "Ready" fires.
local function LoadDB()
    local db = UpdraftDB
    if type(db) ~= "table" or (db.version or 0) > DB_VERSION then db = {} end
    db.version = DB_VERSION
    db.settings = type(db.settings) == "table" and db.settings or {}
    for k, v in pairs(ns.DEFAULTS) do
        if db.settings[k] == nil then db.settings[k] = v end
    end
    db.practiceBest = tonumber(db.practiceBest) or 0
    db.guilds = Table(db.guilds)           -- [guildKey][routeKey][player] = record (plan 5.7)
    db.flightTimes = Table(db.flightTimes) -- [routeKey] = longest measured seconds (ticket #9)
    db.routeNames = Table(db.routeNames)   -- [routeKey] = "Source > Destination" (local names)
    UpdraftDB = db
    ns.db = db

    -- Character data: own bests and the current flight (ticket #4: /reload in a flight).
    local char = UpdraftCharDB
    if type(char) ~= "table" or (char.version or 0) > DB_VERSION then char = {} end
    char.version = DB_VERSION
    char.bests = Table(char.bests)         -- [routeKey] = { score, ts, cv }
    if type(char.flight) ~= "table" then char.flight = nil end
    UpdraftCharDB = char
    ns.char = char
end

-- Call fn after a delay in seconds. Tests replace C_Timer.
function ns.After(seconds, fn)
    C_Timer.After(seconds, fn)
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= addonName then return end
    LoadDB()
    ns.Fire("Ready")
end)
