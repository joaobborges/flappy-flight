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
    -- Tree obstacles (ticket #19, variant D). A tree keeps the shape of the model:
    -- width = height x treeAspect. treeAspect is a constant (not read from the model),
    -- so all clients get the same course. Joao measured 0.990 in game (/ff debug).
    -- Hit shape = the visible tree (measured on Joao's screenshot, 2026-12-10):
    -- a crown (a pill shape: treeCrownW of the tree width, treeCrown of the tree height,
    -- at the gap end) and a trunk (treeTrunk of the tree width) from the crown to the
    -- ground or the top. The bird is a circle. /ff boxes shows the shape in game.
    treeAspect = 0.99, treeCrown = 0.55, treeCrownW = 0.84, treeTrunk = 0.14,
}

-- Course version (ticket #9). Increase it each time Sim.COURSE, the field size or the
-- course generator changes. Records with another version do not count.
Sim.COURSE_VERSION = 2 -- 2: tree hit shape (ticket #19)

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

-- Half width of the widest tree of a pipe pair (the shape, not the hit shape). It is
-- at least pipeW / 2, so the score point is never before the old pipe end: Sim.MaxPipes
-- stays an upper limit.
function Sim.TreeHalfWidth(g, gapY)
    local c = g.c
    local h = math.max(gapY - c.gap / 2, g.H - (gapY + c.gap / 2))
    return math.max(c.pipeW / 2, h * c.treeAspect / 2)
end

-- World X of the pipe center, and the X where the bird passes the pair (the right
-- edge of the widest tree).
function Sim.CenterX(g, p) return p.wx + g.c.pipeW / 2 end
function Sim.PassX(g, p) return p.wx + g.c.pipeW / 2 + p.halfW end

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
        g.pipes[#g.pipes + 1] = { wx = wx, gapY = gapY, passed = false, index = g.nextIndex,
            halfW = Sim.TreeHalfWidth(g, gapY) }
        g.nextIndex = g.nextIndex + 1
    end
    while g.pipes[1] and Sim.PassX(g, g.pipes[1]) - g.scroll < -10 do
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

-- Hit test of one tree (ticket #19). h: tree height. tipY: Y of the tree end at the
-- gap. dir: 1 = bottom tree (tip at the top), -1 = top tree (tip at the bottom).
-- dx0: bird center X - tree center X. by, r: bird center Y and radius.
function Sim.TreeShape(c, h)
    local w = h * c.treeAspect
    local cw, ch = w * c.treeCrownW, h * c.treeCrown
    local R = math.min(cw, ch) / 2
    return cw, ch, R, w * c.treeTrunk
end

local function TreeHit(c, h, tipY, dir, dx0, by, r)
    if h <= 0 then return false end
    local cw, ch, R, tw = Sim.TreeShape(c, h)
    -- Crown: a pill shape. Its center line is horizontal, cw - 2R long.
    local cy = tipY - dir * ch / 2
    local dx = math.max(0, math.abs(dx0) - (cw / 2 - R))
    local dy = math.max(0, math.abs(by - cy) - (ch / 2 - R))
    if dx * dx + dy * dy < (R + r) * (R + r) then return true end
    -- Trunk: a box from the crown to the base of the tree.
    local y1, y2 = tipY - dir * h, tipY - dir * ch
    if y1 > y2 then y1, y2 = y2, y1 end
    local ex = math.max(0, math.abs(dx0) - tw / 2)
    local ey = math.max(0, y1 - by, by - y2)
    return ex * ex + ey * ey < r * r
end

local function Hit(g, p)
    local c = g.c
    local r = c.birdSize / 2
    local dx0 = c.birdX + r + g.scroll - Sim.CenterX(g, p) -- bird center - tree center
    if math.abs(dx0) > p.halfW + r then return false end
    local lo, hi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
    return TreeHit(c, lo, lo, 1, dx0, g.y, r) or TreeHit(c, g.H - hi, hi, -1, dx0, g.y, r)
end
Sim.Hit = Hit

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
        if not p.passed and c.birdX + g.scroll > Sim.PassX(g, p) then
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
