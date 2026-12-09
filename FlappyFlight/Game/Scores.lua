-- Scores: own bests, guild records, ranking, sanity limit and flight times.
-- Data model: plan 5.7. Ranking and offline rows: ticket #13. Sanity limit: ticket #9.

local _, ns = ...
local Sim = ns.Sim

local Scores = {}
ns.Scores = Scores

local MIN_MEASURED = 10 -- seconds: shorter flights are not measured (ticket #9)

-- Roster data from GUILD_ROSTER_UPDATE: [player] = { online = bool, class = "MAGE" }.
local roster, rosterCount = {}, 0

------------------------------------------------------------------------ names
-- Full name "Name-Realm" for a name with or without a realm.
function Scores.FullName(name)
    if not name or name == "" then return nil end
    if name:find("-", 1, true) then return name end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then return name end
    return name .. "-" .. realm
end

function Scores.Me()
    local name, realm = UnitFullName("player")
    if not name then return nil end
    if realm and realm ~= "" then return name .. "-" .. realm end
    return Scores.FullName(name)
end

function Scores.MyClass()
    local _, class = UnitClass("player")
    return class
end

-- "GuildName-Realm", or nil when you are not in a guild (or the data is not ready).
function Scores.GuildKey()
    if not IsInGuild() then return nil end
    local name, _, _, realm = GetGuildInfo("player")
    if not name then return nil end
    if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
    return name .. "-" .. (realm or "")
end

-- The record table of the current guild: [routeKey][player] = record.
function Scores.Guild(create)
    local key = Scores.GuildKey()
    if not key then return nil end
    local g = ns.db.guilds[key]
    if not g and create then
        g = {}
        ns.db.guilds[key] = g
    end
    return g
end

------------------------------------------------------------------------ routes
function Scores.ValidRoute(route)
    return type(route) == "string" and route:match("^%d+%-%d+$") ~= nil
end

function Scores.Reverse(route)
    local a, b = route:match("^(%d+)%-(%d+)$")
    return a and (b .. "-" .. a)
end

function Scores.RouteName(route)
    return ns.db.routeNames[route] or ("Route " .. route)
end

function Scores.SetRouteName(route, src, dst)
    if src and dst then ns.db.routeNames[route] = src .. " > " .. dst end
end

------------------------------------------------------------------------ sanity limit
-- Flight time: own longest measure, else the reverse route, else 15 minutes (ticket #9).
function Scores.FlightTime(route)
    local t = ns.db.flightTimes
    return t[route] or t[Scores.Reverse(route) or ""]
end

function Scores.Limit(route)
    return Sim.Limit(Scores.FlightTime(route))
end

-- Store a measured flight time. Keep the longest. Returns true when it changed.
function Scores.AddFlightTime(route, seconds)
    if not Scores.ValidRoute(route) or not seconds or seconds <= MIN_MEASURED then return false end
    seconds = math.floor(seconds * 10 + 0.5) / 10
    local old = ns.db.flightTimes[route]
    if old and old >= seconds then return false end
    ns.db.flightTimes[route] = seconds
    ns.Fire("LimitChanged", route)
    return true
end

------------------------------------------------------------------------ records
-- True when record a is better than record b: higher score, else earlier time.
function Scores.Better(a, b)
    if not b then return true end
    if a.score ~= b.score then return a.score > b.score end
    return a.ts < b.ts
end

-- Store a guild record of a player. Keep the better record. Returns true when it changed.
-- A record above the sanity limit is kept but hidden (ticket #9).
function Scores.Store(route, player, rec)
    local g = Scores.Guild(true)
    if not g then return false end
    local r = g[route]
    if not r then
        r = {}
        g[route] = r
    end
    local old = r[player]
    if old and old.cv == rec.cv and not Scores.Better(rec, old) then return false end
    r[player] = { score = rec.score, ts = rec.ts, class = rec.class, cv = rec.cv }
    return true
end

-- Remove all records of a player in the current guild (Remove message, ticket #12).
function Scores.RemovePlayer(player)
    local g = Scores.Guild(false)
    if not g then return 0 end
    local n = 0
    for route, r in pairs(g) do
        if r[player] then
            r[player] = nil
            n = n + 1
        end
        if next(r) == nil then g[route] = nil end
    end
    return n
end

function Scores.MyBest(route)
    local b = ns.char.bests[route]
    if b and b.cv == Sim.COURSE_VERSION then return b end
    return nil
end

-- A run on a route ended. Store a new personal best. Returns the record or nil.
function Scores.RunEnded(route, score)
    if not Scores.ValidRoute(route) or score <= 0 then return nil end
    local old = Scores.MyBest(route)
    if old and old.score >= score then return nil end
    local rec = { score = score, ts = time(), cv = Sim.COURSE_VERSION }
    ns.char.bests[route] = rec
    ns.db.lastRoute = route
    ns.Fire("NewBest", route, rec)
    return rec
end

-- All own bests with the current course version: list of { route, score, ts }.
function Scores.MyBests()
    local list = {}
    for route, b in pairs(ns.char.bests) do
        if b.cv == Sim.COURSE_VERSION and Scores.ValidRoute(route) then
            list[#list + 1] = { route = route, score = b.score, ts = b.ts }
        end
    end
    table.sort(list, function(a, b) return a.route < b.route end)
    return list
end

function Scores.ResetMine()
    ns.char.bests = {}
    ns.Fire("ScoresChanged")
end

------------------------------------------------------------------------ ranking
-- Leaderboard rows for a route, best first (ticket #13).
-- Each row: { rank, name, player, score, ts, class, online, me, notShared }.
-- Equal scores: the earlier time is first, and both get the same rank.
function Scores.Rows(route)
    local me = Scores.Me()
    local limit = Scores.Limit(route)
    local rows = {}
    local g = Scores.Guild(false)
    local r = g and g[route]
    if r then
        for player, rec in pairs(r) do
            if player ~= me and rec.cv == Sim.COURSE_VERSION and rec.score <= limit then
                local info = roster[player]
                rows[#rows + 1] = {
                    player = player, score = rec.score, ts = rec.ts,
                    class = (info and info.class) or rec.class,
                    online = rosterCount == 0 or (info and info.online) or false,
                }
            end
        end
    end
    local mine = Scores.MyBest(route)
    if mine then
        rows[#rows + 1] = {
            player = me or "?", score = mine.score, ts = mine.ts, class = Scores.MyClass(),
            online = true, me = true, notShared = ns.db.settings.share ~= true,
        }
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.ts ~= b.ts then return a.ts < b.ts end
        return a.player < b.player
    end)
    for i, row in ipairs(rows) do
        row.name = row.player:match("^([^-]+)") or row.player
        if i > 1 and rows[i - 1].score == row.score then
            row.rank = rows[i - 1].rank
        else
            row.rank = i
        end
    end
    return rows
end

-- Routes for the route list: the last route first, then all routes with guild
-- records or an own best, sorted by name (ticket #13).
function Scores.Routes()
    local set = {}
    local g = Scores.Guild(false)
    if g then
        for route, r in pairs(g) do
            if next(r) ~= nil then set[route] = true end
        end
    end
    for route in pairs(ns.char.bests) do
        if Scores.MyBest(route) then set[route] = true end
    end
    local last = ns.db.lastRoute
    local list = {}
    for route in pairs(set) do
        if route ~= last then list[#list + 1] = route end
    end
    table.sort(list, function(a, b)
        local na, nb = Scores.RouteName(a), Scores.RouteName(b)
        if na ~= nb then return na < nb end
        return a < b
    end)
    if last and Scores.ValidRoute(last) then table.insert(list, 1, last) end
    return list
end

------------------------------------------------------------------------ roster
-- Ask the server for the guild roster. The server limits how often it answers.
function Scores.RequestRoster()
    if not IsInGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

function Scores.IsOnline(player)
    local info = roster[player]
    return info and info.online or false
end

-- Read the roster. Remove the records of players who are not in the guild (plan 5.7).
ns.On("GUILD_ROSTER_UPDATE", function()
    if not IsInGuild() then return end
    local n = GetNumGuildMembers()
    if not n or n == 0 then return end
    local new = {}
    for i = 1, n do
        local name, _, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        local full = Scores.FullName(name)
        if full then new[full] = { online = online and true or false, class = class } end
    end
    roster, rosterCount = new, n
    local g = Scores.Guild(false)
    if g then
        for route, r in pairs(g) do
            for player in pairs(r) do
                if not new[player] then r[player] = nil end
            end
            if next(r) == nil then g[route] = nil end
        end
    end
    ns.Fire("ScoresChanged")
end)

-- For the tests.
function Scores.SetRoster(list)
    roster, rosterCount = list or {}, 0
    for _ in pairs(roster) do rosterCount = rosterCount + 1 end
end
