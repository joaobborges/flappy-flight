-- Game simulation: physics, course, collisions and score.
-- Pure Lua 5.1: no WoW API here, so tools/test can run it outside the game.
-- Units: pixels and seconds. Y goes up from the bottom of the play field.

local _, ns = ...
local Sim = {}
ns.Sim = Sim

Sim.STEP = 1 / 60 -- fixed time step (plan 5.6): the same physics at 30 and 144 FPS

-- Play field size. It is part of the course: the gap positions depend on the height.
Sim.FIELD_W, Sim.FIELD_H = 480, 280

-- Course constants: Joao's choice (ticket #8, preset "chosen"): floaty physics, harder course.
Sim.COURSE = {
    gravity = 900, flap = 330, maxFall = 450,
    speed = 90, speedUp = 2.5, maxSpeed = 170,
    spacing = 160, gap = 105, margin = 30,
    birdX = 70, birdSize = 22, pipeW = 46, firstPipe = 320,
}

-- Course version (ticket #9). Increase it each time Sim.COURSE, the field size or the
-- course generator changes. Records with another version do not count.
Sim.COURSE_VERSION = 1

-- Sanity limit (ticket #9): possible pipes x 1.1, and the time for a flight with no measure.
Sim.LIMIT_FACTOR = 1.1
Sim.DEFAULT_FLIGHT_TIME = 15 * 60

-- Seeded random generator (Park-Miller). All products stay below 2^53, so all clients
-- get the same numbers. Do not use math.random: the course must be the same for all players.
function Sim.Random(seed)
    local s = seed % 2147483647
    if s <= 0 then s = s + 2147483646 end
    return function()
        s = (s * 16807) % 2147483647
        return (s - 1) / 2147483646
    end
end

-- Seed for a route key (for example "4-2"). The same key gives the same seed on all
-- clients. The course version is part of the seed.
function Sim.RouteSeed(routeKey)
    local h = 5381
    local text = Sim.COURSE_VERSION .. ":" .. tostring(routeKey)
    for i = 1, #text do
        h = (h * 33 + text:byte(i)) % 2147483647
    end
    if h == 0 then h = 1 end
    return h
end

-- Make a new run. c: course constants (default Sim.COURSE). seed: course seed.
function Sim.New(seed, c)
    c = c or Sim.COURSE
    local W, H = Sim.FIELD_W, Sim.FIELD_H
    local g = {
        c = c, seed = seed, W = W, H = H, rand = Sim.Random(seed),
        y = H * 0.55, vy = 0, prevY = H * 0.55,
        scroll = 0, prevScroll = 0, speed = c.speed,
        pipes = {}, nextIndex = 0, score = 0, time = 0, steps = 0,
        state = "ready", flaps = 0,
    }
    Sim.Fill(g)
    return g
end

-- Pipes are in world X. Screen X = world X - scroll.
-- Fill adds pipes in front of the bird and removes the pipes that are off the field.
function Sim.Fill(g)
    local c = g.c
    while true do
        local wx = c.firstPipe + g.nextIndex * c.spacing
        if wx - g.scroll > g.W + c.spacing then break end
        local lo = c.margin + c.gap / 2
        local hi = g.H - c.margin - c.gap / 2
        local gapY = lo + (hi - lo) * g.rand()
        g.pipes[#g.pipes + 1] = { wx = wx, gapY = gapY, passed = false, index = g.nextIndex }
        g.nextIndex = g.nextIndex + 1
    end
    while g.pipes[1] and g.pipes[1].wx + c.pipeW - g.scroll < (c.tree and -100 or -10) do
        table.remove(g.pipes, 1)
    end
end

-- One flap. The first flap starts the run.
function Sim.Flap(g)
    if g.state == "ready" then g.state = "play" end
    if g.state ~= "play" then return end
    g.vy = g.c.flap
    g.flaps = g.flaps + 1
end

-- Stop the run (for example at landing). The score stays.
function Sim.Stop(g)
    if g.state == "play" then g.state = "over" end
end

local function Hit(g, p)
    local c = g.c
    local half = c.birdSize / 2
    local bx = c.birdX + g.scroll -- bird world X (left edge)
    local lo, hi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
    if c.tree then
        -- PROTOTYPE (ticket #19): the hit box is the box around the tree model,
        -- treeShrink as wide, with round corners at the gap end (radius =
        -- treeRound x half width). The bird is a circle. Joao 11:09: no hits on
        -- the empty corners of the box.
        local cx = p.wx + c.pipeW / 2
        local bcx, r = bx + half, half
        local function TreeHit(h, tipY, dir)
            local w = h * c.treeAspect * (c.treeShrink or 1)
            local R = w / 2 * (c.treeRound or 0)
            local dx = math.max(0, math.abs(bcx - cx) - (w / 2 - R))
            local core = tipY - dir * R
            local dy = math.max(0, dir * (g.y - core))
            return dx * dx + dy * dy < (R + r) * (R + r)
        end
        return TreeHit(lo, lo, 1) or TreeHit(g.H - hi, hi, -1)
    end
    if bx + c.birdSize <= p.wx or bx >= p.wx + c.pipeW then return false end
    return (g.y - half) < lo or (g.y + half) > hi
end

-- PROTOTYPE (ticket #19): right edge of the widest tree of a pipe pair.
local function PassX(g, p)
    local c = g.c
    if not c.tree then return p.wx + c.pipeW end
    local lo, hi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
    return p.wx + c.pipeW / 2 + math.max(lo, g.H - hi) * c.treeAspect * (c.treeShrink or 1) / 2
end

-- One fixed step. Returns true when the bird passed a pipe in this step.
function Sim.Step(g)
    local c, dt = g.c, Sim.STEP
    g.prevY, g.prevScroll = g.y, g.scroll
    if g.state == "ready" then
        g.time = g.time + dt
        g.y = g.H * 0.55 + math.sin(g.time * 4) * 6 -- small bob before the start
        g.prevY = g.y
        return false
    end
    if g.state ~= "play" then return false end
    if g.steps == 0 then g.time = 0 end -- run time starts at the first flap
    g.steps = g.steps + 1
    g.time = g.time + dt
    g.vy = g.vy - c.gravity * dt
    if g.vy < -c.maxFall then g.vy = -c.maxFall end
    g.y = g.y + g.vy * dt
    local half = c.birdSize / 2
    if g.y > g.H - half then -- ceiling: stop, no death
        g.y = g.H - half
        if g.vy > 0 then g.vy = 0 end
    end
    g.scroll = g.scroll + g.speed * dt
    Sim.Fill(g)
    if g.y - half <= 0 then -- ground
        g.y = half
        g.state = "dead"
        return false
    end
    local passed = false
    for _, p in ipairs(g.pipes) do
        if Hit(g, p) then
            g.state = "dead"
            return passed
        end
        if not p.passed and c.birdX + g.scroll > PassX(g, p) then
            p.passed = true
            passed = true
            g.score = g.score + 1
            g.speed = math.min(c.maxSpeed, g.speed + c.speedUp)
        end
    end
    return passed
end

-- The most pipes that a perfect player can pass in a number of seconds (ticket #9).
-- It runs the speed ramp from the live constants: speed + speedUp for each pipe passed.
function Sim.MaxPipes(seconds, c)
    c = c or Sim.COURSE
    local t, n, speed = 0, 0, c.speed
    local dist = c.firstPipe + c.pipeW - c.birdX -- scroll to pass the first pipe
    while true do
        local dt = dist / speed
        if t + dt > seconds then return n end
        t = t + dt
        n = n + 1
        speed = math.min(c.maxSpeed, speed + c.speedUp)
        dist = c.spacing
    end
end

-- Sanity limit for a flight time in seconds (nil: no measure, use 15 minutes).
function Sim.Limit(seconds, c)
    return math.floor(Sim.MaxPipes(seconds or Sim.DEFAULT_FLIGHT_TIME, c) * Sim.LIMIT_FACTOR)
end
