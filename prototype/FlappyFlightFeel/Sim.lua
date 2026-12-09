-- PROTOTYPE (throwaway). Game simulation for ticket "Prototype the game feel".
-- Pure Lua: no WoW API here, so it can run outside the game for tests.
-- Units: pixels and seconds. Y goes up from the bottom of the play field.

-- Same pattern as Forever BiS: no globals, modules share the add-on namespace.
local _, ns = ...
local Sim = {}
ns.Sim = Sim

Sim.STEP = 1 / 60 -- fixed time step (plan 5.6)

-- Presets to compare. Change any value in game with /ff set <name> <value>.
Sim.PRESETS = {
  classic = { gravity = 1400, flap = 420, maxFall = 600, speed = 110, speedUp = 2,  maxSpeed = 170, spacing = 150, gap = 105, birdX = 70, birdSize = 22, pipeW = 46, firstPipe = 320, margin = 40 },
  floaty  = { gravity = 900,  flap = 330, maxFall = 450, speed = 90,  speedUp = 1.5,maxSpeed = 140, spacing = 160, gap = 120, birdX = 70, birdSize = 22, pipeW = 46, firstPipe = 320, margin = 40 },
  snappy  = { gravity = 1900, flap = 470, maxFall = 750, speed = 130, speedUp = 3,  maxSpeed = 200, spacing = 140, gap = 100, birdX = 70, birdSize = 22, pipeW = 46, firstPipe = 320, margin = 40 },
  -- Joao's choice (2026-12-09): floaty physics, harder course. Margin 30 for the lower, wide field.
  chosen  = { gravity = 900,  flap = 330, maxFall = 450, speed = 90,  speedUp = 2.5,maxSpeed = 170, spacing = 160, gap = 105, birdX = 70, birdSize = 22, pipeW = 46, firstPipe = 320, margin = 30 },
}
Sim.ORDER = { "gravity", "flap", "maxFall", "speed", "speedUp", "maxSpeed", "spacing", "gap", "birdX", "birdSize", "pipeW", "firstPipe", "margin" }

function Sim.copy(t) local r = {} for k, v in pairs(t) do r[k] = v end return r end

-- Seeded random generator (Park-Miller). All products stay below 2^53.
local function rng(seed)
  local s = seed % 2147483647
  if s <= 0 then s = s + 2147483646 end
  return function()
    s = (s * 16807) % 2147483647
    return (s - 1) / 2147483646
  end
end
Sim.rng = rng

-- Make a new run. W, H: size of the play field.
function Sim.new(c, seed, W, H)
  local g = { c = c, seed = seed, W = W, H = H, rand = rng(seed),
    y = H * 0.55, vy = 0, prevY = H * 0.55,
    scroll = 0, prevScroll = 0, speed = c.speed,
    pipes = {}, nextIndex = 0, score = 0, time = 0, steps = 0,
    state = "ready", flaps = 0 }
  Sim.fill(g)
  return g
end

-- Pipes live in world X. Screen X = world X - scroll.
function Sim.fill(g)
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
  while g.pipes[1] and g.pipes[1].wx + g.c.pipeW - g.scroll < -10 do
    table.remove(g.pipes, 1)
  end
end

function Sim.flap(g)
  if g.state == "ready" then g.state = "play" end
  if g.state ~= "play" then return end
  g.vy = g.c.flap
  g.flaps = g.flaps + 1
end

local function hit(g, p)
  local c = g.c
  local half = c.birdSize / 2
  local bx = c.birdX + g.scroll -- bird world X (left edge)
  if bx + c.birdSize <= p.wx or bx >= p.wx + c.pipeW then return false end
  return (g.y - half) < (p.gapY - c.gap / 2) or (g.y + half) > (p.gapY + c.gap / 2)
end

-- One fixed step.
function Sim.step(g)
  local c, dt = g.c, Sim.STEP
  g.prevY, g.prevScroll = g.y, g.scroll
  if g.state == "ready" then
    g.time = g.time + dt
    g.y = g.H * 0.55 + math.sin(g.time * 4) * 6 -- small bob before start
    g.prevY = g.y
    return
  end
  if g.state ~= "play" then return end
  g.steps = g.steps + 1
  g.time = g.time + dt
  g.vy = g.vy - c.gravity * dt
  if g.vy < -c.maxFall then g.vy = -c.maxFall end
  g.y = g.y + g.vy * dt
  local half = c.birdSize / 2
  if g.y > g.H - half then g.y = g.H - half; if g.vy > 0 then g.vy = 0 end end -- ceiling: stop, no death
  g.scroll = g.scroll + g.speed * dt
  Sim.fill(g)
  if g.y - half <= 0 then g.y = half; g.state = "dead"; return end -- ground
  for _, p in ipairs(g.pipes) do
    if hit(g, p) then g.state = "dead"; return end
    if not p.passed and c.birdX + g.scroll > p.wx + c.pipeW then
      p.passed = true
      g.score = g.score + 1
      g.speed = math.min(c.maxSpeed, g.speed + c.speedUp)
    end
  end
end

-- Theoretical maximum pipes per second at top speed (input for the sanity limit).
function Sim.maxPipesPerSecond(c) return c.maxSpeed / c.spacing end
