-- Test for the game simulation (Game/Sim.lua) in plain Lua 5.1.
-- Usage: lua5.1 tools/test/sim.lua   (run from the repo root)
-- It checks the seeded course, the route seed, the max-pipes count for the sanity limit,
-- and lets a simple bot play at 30 and 144 FPS.

local ns = {}
assert(loadfile("FlappyFlight/Game/Sim.lua"))("FlappyFlight", ns)
local Sim = ns.Sim
local fails = 0
local function check(ok, msg)
    if not ok then fails = fails + 1 end
    print((ok and "ok   " or "FAIL ") .. msg)
end

-- 1. The chosen constants (ticket #8) and the field size.
local c = Sim.COURSE
check(c.gravity == 900 and c.flap == 330 and c.maxFall == 450 and c.speed == 90
    and c.speedUp == 2.5 and c.maxSpeed == 170 and c.spacing == 160 and c.gap == 105
    and c.margin == 30, "course constants are the chosen preset")
check(Sim.FIELD_W == 480 and Sim.FIELD_H == 280, "play field is 480 x 280")

-- 2. The same seed gives the same course. Another seed gives another course.
local a, b, d = Sim.New(42), Sim.New(42), Sim.New(43)
local same, diff = true, false
for i = 1, #a.pipes do
    if a.pipes[i].gapY ~= b.pipes[i].gapY then same = false end
    if a.pipes[i].gapY ~= d.pipes[i].gapY then diff = true end
end
check(same, "same seed gives the same course")
check(diff, "other seed gives another course")

-- 3. Each gap stays inside the field with the margin.
local inside = true
for _ = 1, 500 do
    Sim.Fill(a)
    for _, p in ipairs(a.pipes) do
        if p.gapY - c.gap / 2 < c.margin - 1e-9 or p.gapY + c.gap / 2 > a.H - c.margin + 1e-9 then
            inside = false
        end
    end
    a.scroll = a.scroll + 50
end
check(inside, "gaps stay inside the margins")

-- 4. Route seed: stable, different for the reverse route, and in the generator range.
check(Sim.RouteSeed("4-2") == Sim.RouteSeed("4-2"), "route seed is stable")
check(Sim.RouteSeed("4-2") ~= Sim.RouteSeed("2-4"), "reverse route has another seed")
local s = Sim.RouteSeed("4-2")
check(s >= 1 and s < 2147483647 and s == math.floor(s), "route seed is an integer in range")
-- A fixed value: if this changes, the course of each route changes (increase COURSE_VERSION).
print("     route seed 4-2 = " .. s)

-- 5. Max pipes and the sanity limit (ticket #9).
check(Sim.MaxPipes(0) == 0, "no pipes in 0 s")
check(Sim.Limit(82) == 80, ("limit for 82 s is 80 (got %d)"):format(Sim.Limit(82)))
check(Sim.Limit(900) == 1036, ("limit for 15 min is 1036 (got %d)"):format(Sim.Limit(900)))
check(Sim.Limit(nil) == Sim.Limit(900), "no measure uses 15 min")
print(("     limit for 5 min = %d"):format(Sim.Limit(300)))

-- 6. A bot plays 20 courses at 30 and 144 FPS. It never beats the max-pipes count,
-- and the run state stays correct.
local function Play(fps, seed)
    local g = Sim.New(seed)
    Sim.Flap(g)
    local acc = 0
    while g.state == "play" and g.time < 900 do
        acc = acc + 1 / fps
        while acc >= Sim.STEP do Sim.Step(g); acc = acc - Sim.STEP end
        local target
        for _, p in ipairs(g.pipes) do
            if p.wx + c.pipeW > c.birdX + g.scroll then target = p.gapY; break end
        end
        if g.y < (target or 140) - 18 and g.vy < 0 then Sim.Flap(g) end
    end
    return g
end

for _, fps in ipairs({ 30, 144 }) do
    local total, best, belowMax = 0, 0, true
    for seed = 1, 20 do
        local g = Play(fps, seed)
        total = total + g.score
        if g.score > best then best = g.score end
        if g.score > Sim.MaxPipes(g.time) then belowMax = false end
    end
    check(total > 0, ("%3d FPS: bot average %.0f, best %d"):format(fps, total / 20, best))
    check(belowMax, ("%3d FPS: each score is at or below the max-pipes count"):format(fps))
end

-- 7. Stop (landing) ends a run with its score; a flap after it does nothing.
local g = Sim.New(7)
Sim.Flap(g)
for _ = 1, 30 do Sim.Step(g) end
Sim.Stop(g)
check(g.state == "over", "stop ends the run")
Sim.Flap(g)
check(g.state == "over", "flap after stop does nothing")

print(fails == 0 and "all checks passed" or (fails .. " checks failed"))
os.exit(fails == 0 and 0 or 1)
