-- PROTOTYPE (throwaway). Window, input and slash commands for /ff play.
local addonName, ns = ...
local Sim = ns.Sim
local W, H = 500, 360          -- window size: horizontal (Joao, 2026-12-09; was 260 x 440 in plan 5.2)
local FW, FH = 480, 280        -- play field size inside the window
local LAYOUT = "wide"          -- change this to reset old saved values once
local POOL = 8                 -- pipe pairs in the texture pool (plan 5.6)

local db, c, game, seedFixed
local frame, field, bird, ground, scoreText, infoText, statsText
local pipeTex = {}
local acc, fpsMin, fpsMax, fpsSum, fpsN = 0, 999, 0, 0, 0
local deadAt = 0
local oldMaxFps

local function say(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFF feel:|r " .. msg) end

local function newRun()
  local seed = seedFixed or (math.floor(GetTime() * 1000) % 2147483646 + 1)
  game = Sim.new(c, seed, FW, FH)
  acc, fpsMin, fpsMax, fpsSum, fpsN = 0, 999, 0, 0, 0
end

local function render(alpha)
  local g = game
  local y = g.prevY + (g.y - g.prevY) * alpha
  local scroll = g.prevScroll + (g.scroll - g.prevScroll) * alpha
  bird:SetSize(c.birdSize, c.birdSize)
  bird:ClearAllPoints()
  bird:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", c.birdX, y - c.birdSize / 2)
  local tilt = math.max(-1.2, math.min(0.5, g.vy / 800))
  if bird.SetRotation then bird:SetRotation(tilt) end
  for i = 1, POOL do
    local p, top, bot = g.pipes[i], pipeTex[i].top, pipeTex[i].bot
    local x = p and (p.wx - scroll)
    if p and x < FW and x + c.pipeW > 0 then
      local x1, x2 = math.max(0, x), math.min(FW, x + c.pipeW)
      local gapLo, gapHi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
      bot:ClearAllPoints(); bot:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x1, 0)
      bot:SetSize(x2 - x1, math.max(1, gapLo)); bot:Show()
      top:ClearAllPoints(); top:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x1, gapHi)
      top:SetSize(x2 - x1, math.max(1, FH - gapHi)); top:Show()
    else
      top:Hide(); bot:Hide()
    end
  end
  scoreText:SetText(g.score)
  if g.state == "ready" then infoText:SetText("Click or Space to flap")
  elseif g.state == "dead" then infoText:SetText(("Score %d  -  click to try again"):format(g.score))
  else infoText:SetText("") end
  local fps = GetFramerate()
  statsText:SetText(("FPS %.0f (min %.0f max %.0f)  seed %d\nspeed %.0f  vy %.0f  time %.1fs  flaps %d\npreset %s  /ff show for all values")
    :format(fps, fpsMin == 999 and fps or fpsMin, fpsMax, g.seed, g.speed, g.vy, g.time, g.flaps, db.preset))
end

local function onDeath()
  deadAt = GetTime()
  local g = game
  local pps = g.time > 0 and g.score / g.time or 0
  local avgFps = fpsN > 0 and fpsSum / fpsN or 0
  say(("run end: score %d, %.1f s, %.3f pipes/s, avg FPS %.0f (min %.0f), preset %s")
    :format(g.score, g.time, pps, avgFps, fpsMin == 999 and 0 or fpsMin, db.preset))
  db.runs = db.runs or {}
  table.insert(db.runs, { score = g.score, time = g.time, fps = avgFps, preset = db.preset, c = Sim.copy(c), seed = g.seed })
  if db.best == nil or g.score > db.best then db.best = g.score end
end

local function onUpdate(_, elapsed)
  if elapsed > 0.25 then elapsed = 0.25 end -- after a hitch, do not run too many steps
  local fps = GetFramerate()
  if game.state == "play" then
    fpsN, fpsSum = fpsN + 1, fpsSum + fps
    if fps < fpsMin then fpsMin = fps end
    if fps > fpsMax then fpsMax = fps end
  end
  acc = acc + elapsed
  while acc >= Sim.STEP do
    local was = game.state
    Sim.step(game)
    acc = acc - Sim.STEP
    if was == "play" and game.state == "dead" then onDeath() end
  end
  render(acc / Sim.STEP)
end

local function press()
  if game.state == "dead" then
    if GetTime() - deadAt > 0.5 then newRun() end -- short delay so a late click does not skip the result
    return
  end
  Sim.flap(game)
end

local function build()
  frame = CreateFrame("Frame", "FlappyFlightFeelFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetSize(W, H)
  frame:SetPoint(db.point or "CENTER", UIParent, db.point or "CENTER", db.x or 250, db.y or 0)
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true); frame:EnableMouse(true); frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(f) if IsShiftKeyDown() then f:StartMoving() end end)
  frame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    local p, _, _, x, y = f:GetPoint(); db.point, db.x, db.y = p, x, y
  end)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 } })
  end

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", 0, -10); title:SetText("Flappy Flight - feel test")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() frame:Hide() end)

  field = CreateFrame("Frame", nil, frame)
  field:SetSize(FW, FH); field:SetPoint("TOP", 0, -30)
  if field.SetClipsChildren then field:SetClipsChildren(true) end
  local sky = field:CreateTexture(nil, "BACKGROUND"); sky:SetAllPoints(); sky:SetColorTexture(0.25, 0.45, 0.7, 1)

  for i = 1, POOL do
    local t = field:CreateTexture(nil, "ARTWORK"); t:SetColorTexture(0.2, 0.65, 0.2, 1)
    local b = field:CreateTexture(nil, "ARTWORK"); b:SetColorTexture(0.2, 0.65, 0.2, 1)
    pipeTex[i] = { top = t, bot = b }
  end

  bird = field:CreateTexture(nil, "OVERLAY")
  bird:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_Bronze")
  bird:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  ground = field:CreateTexture(nil, "OVERLAY"); ground:SetColorTexture(0.45, 0.3, 0.15, 1)
  ground:SetPoint("BOTTOMLEFT"); ground:SetPoint("BOTTOMRIGHT"); ground:SetHeight(2)

  scoreText = field:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
  scoreText:SetPoint("TOP", 0, -8)
  infoText = field:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  infoText:SetPoint("CENTER", 0, 40)
  statsText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  statsText:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 2, -8); statsText:SetJustifyH("LEFT")

  -- Mouse: a click anywhere in the play field is one flap.
  field:EnableMouse(true)
  field:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then press() end end)

  -- Space: keep only Space in the window, all other keys go to the game. Never change this in combat.
  frame:EnableKeyboard(true)
  frame:SetScript("OnKeyDown", function(f, key)
    if InCombatLockdown() then return end
    if key == "SPACE" then f:SetPropagateKeyboardInput(false); press()
    else f:SetPropagateKeyboardInput(true) end
  end)
  -- Give the keyboard back after each Space, so no key is caught if combat starts.
  frame:SetScript("OnKeyUp", function(f, key)
    if key == "SPACE" and not InCombatLockdown() then f:SetPropagateKeyboardInput(true) end
  end)

  frame:SetScript("OnShow", function(f) newRun(); f:SetScript("OnUpdate", onUpdate) end)
  frame:SetScript("OnHide", function(f) f:SetScript("OnUpdate", nil) end) -- no CPU when hidden
  frame:Hide()
end

local function show()
  say(("preset %s. Max pipes/s at top speed: %.3f"):format(db.preset, Sim.maxPipesPerSecond(c)))
  local line = {}
  for _, k in ipairs(Sim.ORDER) do line[#line + 1] = k .. "=" .. c[k] end
  say(table.concat(line, "  "))
  say(("best %s, runs saved %d, seed %s"):format(tostring(db.best or "-"), db.runs and #db.runs or 0, seedFixed and tostring(seedFixed) or "random"))
end

local function help()
  say("/ff play - open the game window (shift-drag to move)")
  say("/ff preset chosen|classic|floaty|snappy - load a preset")
  say("/ff set <name> <value> - change one value, for example /ff set gravity 1200")
  say("/ff show - show all values")
  say("/ff seed <n>|off - fixed course or random course")
  say("/ff fps <n>|off - limit the frame rate (maxfps) to test low FPS")
  say("/ff runs - show the last 10 runs.  /ff clear - delete the saved runs")
end

SLASH_FLAPPYFLIGHTFEEL1 = "/ff"
SlashCmdList.FLAPPYFLIGHTFEEL = function(msg)
  local cmd, a, b = strsplit(" ", strtrim(msg or ""):lower())
  if cmd == "play" then
    if frame:IsShown() then newRun() else frame:Show() end
  elseif cmd == "preset" and Sim.PRESETS[a] then
    db.preset = a; db.c = Sim.copy(Sim.PRESETS[a]); c = db.c; newRun(); show()
  elseif cmd == "set" and a then
    local key
    for _, k in ipairs(Sim.ORDER) do if k:lower() == a then key = k end end
    local v = tonumber(b)
    if not key or not v then say("unknown name or value. Use /ff show for the names."); return end
    c[key] = v; db.preset = db.preset:gsub("%*$", "") .. "*"; newRun(); say(key .. " = " .. v)
  elseif cmd == "show" then show()
  elseif cmd == "seed" then
    seedFixed = tonumber(a); say("seed " .. (seedFixed and tostring(seedFixed) or "random")); newRun()
  elseif cmd == "fps" then
    if a == "off" then
      if oldMaxFps then SetCVar("maxfps", oldMaxFps); say("maxfps back to " .. oldMaxFps); oldMaxFps = nil end
    elseif tonumber(a) then
      oldMaxFps = oldMaxFps or GetCVar("maxfps")
      SetCVar("maxfps", a); say("maxfps " .. a .. ". Use /ff fps off to restore.")
    end
  elseif cmd == "runs" then
    local runs = db.runs or {}
    for i = math.max(1, #runs - 9), #runs do
      local r = runs[i]
      say(("%d. score %d  %.1fs  %.3f p/s  FPS %.0f  %s"):format(i, r.score, r.time, r.time > 0 and r.score / r.time or 0, r.fps, r.preset))
    end
  elseif cmd == "clear" then db.runs = {}; db.best = nil; say("runs deleted")
  else help() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, _, name)
  if name ~= addonName then return end
  FlappyFlightFeelDB = FlappyFlightFeelDB or {}
  db = FlappyFlightFeelDB
  if db.layout ~= LAYOUT then -- first load of the wide window: start from the chosen preset and the screen center
    db.layout, db.preset, db.c = LAYOUT, "chosen", Sim.copy(Sim.PRESETS.chosen)
    db.point, db.x, db.y = "CENTER", 0, 0
  end
  db.preset = db.preset or "chosen"
  db.c = db.c or Sim.copy(Sim.PRESETS.chosen)
  for k, v in pairs(Sim.PRESETS.chosen) do if db.c[k] == nil then db.c[k] = v end end
  c = db.c
  build()
  newRun()
  say("loaded. Type /ff play.")
end)
