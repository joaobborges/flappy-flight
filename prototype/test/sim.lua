-- PROTOTYPE test for the game simulation, in plain Lua 5.1 (same style as Forever BiS tools/test).
-- Usage: lua5.1 prototype/test/sim.lua   (run from the repo root)
-- It loads Sim.lua with an add-on namespace, checks the seeded course,
-- and lets a simple bot play each preset at 30 and 144 FPS.

local ns = {}
assert(loadfile("prototype/FlappyFlightFeel/Sim.lua"))("FlappyFlightFeel", ns)
local Sim = ns.Sim
local fails = 0
local function check(ok, msg)
    if not ok then fails = fails + 1 end
    print((ok and "ok   " or "FAIL ") .. msg)
end

-- 1. The same seed gives the same course. A different seed gives a different course.
local a = Sim.new(Sim.copy(Sim.PRESETS.classic), 42, 480, 280)
local b = Sim.new(Sim.copy(Sim.PRESETS.classic), 42, 480, 280)
local d = Sim.new(Sim.copy(Sim.PRESETS.classic), 43, 480, 280)
local same, diff = true, false
for i = 1, #a.pipes do
    if a.pipes[i].gapY ~= b.pipes[i].gapY then same = false end
    if a.pipes[i].gapY ~= d.pipes[i].gapY then diff = true end
end
check(same, "same seed gives the same course")
check(diff, "other seed gives another course")

-- 2. Each gap stays inside the field with the margin.
local inside = true
for _ = 1, 500 do Sim.fill(a); a.scroll = a.scroll + 50 end
for _, p in ipairs(a.pipes) do
    local c = a.c
    if p.gapY - c.gap / 2 < c.margin - 1e-9 or p.gapY + c.gap / 2 > a.H - c.margin + 1e-9 then inside = false end
end
check(inside, "gaps stay inside the margins")

-- 3. A bot plays 20 courses for each preset at 30 and 144 FPS.
local function play(name, fps, seed)
    local c = Sim.copy(Sim.PRESETS[name])
    local g = Sim.new(c, seed, 480, 280)
    Sim.flap(g)
    local acc = 0
    while g.state == "play" and g.time < 900 do
        acc = acc + 1 / fps
        while acc >= Sim.STEP do Sim.step(g); acc = acc - Sim.STEP end
        local target
        for _, p in ipairs(g.pipes) do
            if p.wx + c.pipeW > c.birdX + g.scroll then target = p.gapY; break end
        end
        if g.y < (target or 140) - 18 and g.vy < 0 then Sim.flap(g) end
    end
    return g
end

for _, name in ipairs({ "chosen", "floaty", "classic", "snappy" }) do
    for _, fps in ipairs({ 30, 144 }) do
        local total, best, sumT = 0, 0, 0
        for seed = 1, 20 do
            local g = play(name, fps, seed)
            total, sumT = total + g.score, sumT + g.time
            if g.score > best then best = g.score end
        end
        local pps = sumT > 0 and total / sumT or 0
        check(total > 0, ("%-7s %3d FPS: bot avg %.0f, best %d, %.3f pipes/s"):format(name, fps, total / 20, best, pps))
        check(pps <= Sim.maxPipesPerSecond(Sim.PRESETS[name]),
            ("%-7s %3d FPS: pipes/s below the max %.3f"):format(name, fps, Sim.maxPipesPerSecond(Sim.PRESETS[name])))
    end
end

print(fails == 0 and "all checks passed" or (fails .. " checks failed"))
os.exit(fails == 0 and 0 or 1)
