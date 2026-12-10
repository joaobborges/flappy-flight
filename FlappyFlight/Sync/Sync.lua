-- Guild sync (phase 3, option A): each client sends only its own records.
-- Plan 5.8, with the changes from ticket #9 (course version) and ticket #12 (share scores).
--
-- Messages (prefix "FlappyFlight", channel GUILD, protocol version 1):
--   R|1|<cv>|<route>|<score>|<ts>|<class>        new personal best
--   B|1|<cv>|<class>|<route>,<score>,<ts>;...    all own bests (255 bytes for each message)
--   H|1|<addonVersion>                           hello after login
--   X|1                                          remove all records of the sender
--
-- Send only when "share scores" is on. Receive always: the board shows guild scores
-- also when sharing is off.

local _, ns = ...
local Sim, Scores = ns.Sim, ns.Scores

local Sync = {}
ns.Sync = Sync

Sync.PREFIX = "FlappyFlight"
Sync.PROTOCOL = "1"
local MAX_LEN = 255
local MAX_SCORE = 100000
local RETRY_DELAY = 30      -- seconds before a lost message is sent again
local MAX_TRIES = 3
local HELLO_REPLY_GAP = 60  -- seconds: at most one batch for hello replies in this time

local loggedIn = false
local lastBatch = -1000
local batchPending = false
local newerSeen = false
Sync.versions = {} -- [player] = add-on version, from Hello messages in this session

local function Random(lo, hi) return lo + math.random() * (hi - lo) end

------------------------------------------------------------------------ send
-- Own queue when no ChatThrottleLib is loaded: 1 message each second.
local queue, queueRunning = {}, false

local function SendNow(text)
    local r = C_ChatInfo.SendAddonMessage(Sync.PREFIX, text, "GUILD")
    -- 12.x returns a result code (0 = success). Old clients return nothing or a boolean.
    return r == nil or r == true or r == 0
end

local Send -- forward

local function Retry(text, tries)
    if tries >= MAX_TRIES then return end
    ns.After(RETRY_DELAY, function() Send(text, tries + 1) end)
end

local function RunQueue()
    local item = table.remove(queue, 1)
    if not item then
        queueRunning = false
        return
    end
    if IsInGuild() and not SendNow(item.text) then Retry(item.text, item.tries) end
    ns.After(1, RunQueue)
end

function Send(text, tries)
    tries = tries or 1
    if not IsInGuild() then return end
    local ctl = ChatThrottleLib
    if ctl and ctl.SendAddonMessage then
        -- ChatThrottleLib drops some failed sends: use the callback and try again (ticket #6).
        ctl:SendAddonMessage("NORMAL", Sync.PREFIX, text, "GUILD", nil, "FlappyFlight",
            function(_, didSend)
                if didSend == false then Retry(text, tries) end
            end)
        return
    end
    queue[#queue + 1] = { text = text, tries = tries }
    if not queueRunning then
        queueRunning = true
        RunQueue()
    end
end
Sync.Send = Send

local function Sharing() return ns.db.settings.share == true end

------------------------------------------------------------------------ build messages
function Sync.RecordMessage(route, rec, class)
    return table.concat({ "R", Sync.PROTOCOL, Sim.COURSE_VERSION, route, rec.score, rec.ts,
        class or "" }, "|")
end

-- Batch messages for a list of { route, score, ts }. Each message is 255 bytes or less.
function Sync.BatchMessages(list, class)
    local head = table.concat({ "B", Sync.PROTOCOL, Sim.COURSE_VERSION, class or "" }, "|") .. "|"
    local msgs, parts, len = {}, {}, #head
    for _, b in ipairs(list) do
        local item = b.route .. "," .. b.score .. "," .. b.ts
        local add = #item + (#parts > 0 and 1 or 0)
        if len + add > MAX_LEN and #parts > 0 then
            msgs[#msgs + 1] = head .. table.concat(parts, ";")
            parts, len = {}, #head
            add = #item
        end
        parts[#parts + 1] = item
        len = len + add
    end
    if #parts > 0 then msgs[#msgs + 1] = head .. table.concat(parts, ";") end
    return msgs
end

function Sync.SendRecord(route, rec)
    if not Sharing() then return end
    Send(Sync.RecordMessage(route, rec, Scores.MyClass()))
end

function Sync.SendBatch()
    batchPending = false
    if not Sharing() then return end
    lastBatch = GetTime()
    for _, msg in ipairs(Sync.BatchMessages(Scores.MyBests(), Scores.MyClass())) do Send(msg) end
end

function Sync.SendHello()
    if not Sharing() then return end
    Send(table.concat({ "H", Sync.PROTOCOL, ns.version }, "|"))
end

function Sync.SendRemove()
    Send(table.concat({ "X", Sync.PROTOCOL }, "|"))
end

-- One batch later, with a random delay. More calls in the delay give one batch.
local function BatchLater(lo, hi)
    if batchPending then return end
    batchPending = true
    ns.After(Random(lo, hi), Sync.SendBatch)
end

------------------------------------------------------------------------ receive
local function Int(v)
    local n = tonumber(v)
    if n and n >= 0 and n == math.floor(n) then return n end
    return nil
end

-- Store a record from a sender. Give a record alert when it beats your best (D14).
local function Receive(sender, route, score, ts, class)
    if not Scores.ValidRoute(route) or not score or not ts or score > MAX_SCORE then return end
    local rec = { score = score, ts = ts, class = class, cv = Sim.COURSE_VERSION }
    local g = Scores.Guild(false)
    local old = g and g[route] and g[route][sender]
    if not Scores.Store(route, sender, rec) then return false end
    local mine = Scores.MyBest(route)
    if ns.db.settings.alerts and mine and score > mine.score and score <= Scores.Limit(route)
        and not (old and old.cv == rec.cv and old.score > mine.score) then
        ns.Print("%s beat your best on %s: %d (your best: %d).",
            sender:match("^([^-]+)") or sender, Scores.RouteName(route), score, mine.score)
    end
    return true
end

-- Compare versions like "1.2.10" and "1.2.9". Returns true when a is newer than b.
function Sync.Newer(a, b)
    if a == "dev" or b == "dev" then return false end
    local pa, pb = {}, {}
    for n in tostring(a):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y end
    end
    return false
end

function Sync.OnMessage(text, sender)
    sender = Scores.FullName(sender)
    if not sender or sender == Scores.Me() then return end
    local f = {}
    for part in (text .. "|"):gmatch("([^|]*)|") do f[#f + 1] = part end
    local kind, proto = f[1], f[2]
    if proto ~= Sync.PROTOCOL then return end -- unknown protocol version
    local changed = false
    if kind == "R" then
        if Int(f[3]) ~= Sim.COURSE_VERSION then return end
        changed = Receive(sender, f[4], Int(f[5]), Int(f[6]), f[7] ~= "" and f[7] or nil)
    elseif kind == "B" then
        if Int(f[3]) ~= Sim.COURSE_VERSION then return end
        local class = f[4] ~= "" and f[4] or nil
        for route, score, ts in (f[5] or ""):gmatch("([^,;]+),([^,;]+),([^,;]+)") do
            if Receive(sender, route, Int(score), Int(ts), class) then changed = true end
        end
    elseif kind == "H" then
        local version = f[3]
        Sync.versions[sender] = version
        if not newerSeen and Sync.Newer(version, ns.version) then
            newerSeen = true
            ns.Print("A newer version (%s) is available. You have %s.", version, ns.version)
        end
        -- Option A: a member who just logged in does not have our records. Send them
        -- again in one batch, with a random delay, at most one time each minute.
        if Sharing() and GetTime() - lastBatch > HELLO_REPLY_GAP then BatchLater(5, 20) end
    elseif kind == "X" then
        changed = Scores.RemovePlayer(sender) > 0
    end
    if changed then ns.Fire("ScoresChanged") end
end

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
    if prefix ~= Sync.PREFIX or channel ~= "GUILD" then return end
    Sync.OnMessage(text, sender)
end)

------------------------------------------------------------------------ login and settings
local function Start()
    if not Sharing() or not IsInGuild() then return end
    ns.After(Random(3, 8), Sync.SendHello)
    BatchLater(15, 45) -- plan 5.8: 15 to 45 seconds after login, one time each session
end

ns.On("PLAYER_ENTERING_WORLD", function()
    if loggedIn then return end
    loggedIn = true
    if C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(Sync.PREFIX)
    end
    Scores.RequestRoster()
    Start()
end)

ns.Listen("NewBest", function(route, rec)
    Sync.SendRecord(route, rec)
    ns.Fire("ScoresChanged")
end)

-- "share scores" changed (ticket #12). On: send all old bests. Off after on: send Remove.
ns.Listen("ShareChanged", function(on, was)
    if on then
        if loggedIn then
            Sync.SendHello()
            Sync.SendBatch()
        end
    elseif was then
        Sync.SendRemove()
    end
    ns.Fire("ScoresChanged")
end)
