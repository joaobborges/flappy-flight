-- The game window: frame, textures, input and the game loop.
-- The window is in the center of the screen (ticket #13). Shift-drag moves it.
-- The loop runs only while the window shows: no CPU when you do not play.

local _, ns = ...
local Sim = ns.Sim

local Window = {}
ns.Window = Window

local W, H = 500, 360          -- window size: horizontal (ticket #8)
local FW, FH = Sim.FIELD_W, Sim.FIELD_H
local FIELD_TOP = -30          -- play field offset from the top of the window
local RETRY_DELAY = 0.5        -- a late click after a crash does not skip the result
local MAX_ELAPSED = 0.25       -- after a hitch, do not run too many steps

local frame, field, scoreText, titleText, bestText, infoText, statsText
local game, opts
local acc, endAt, openedAt = 0, 0, 0
local boardButton
local newBest = false
local cpuSum, cpuN, cpuMs, cpuAt = 0, 0, 0, 0 -- game loop time in ms (/ff debug)

local function Settings() return ns.db.settings end

local function Best()
    if opts.best then return opts.best end
    return ns.db.practiceBest
end

local function NewSeed()
    -- Random course for practice (ticket #8 decision: /ff play uses a random course).
    return math.floor(GetTime() * 1000) % 2147483646 + 1
end

local function NewRun()
    local seed = opts.seed or NewSeed()
    game = Sim.New(seed)
    acc, newBest = 0, false
    ns.Art.Reset()
end

------------------------------------------------------------------------ render
local function Render(alpha, elapsed)
    local g = game
    local y = g.prevY + (g.y - g.prevY) * alpha
    local scroll = g.prevScroll + (g.scroll - g.prevScroll) * alpha
    ns.Art.Update(g, y, scroll, elapsed or 0)
    scoreText:SetText(g.score)
    bestText:SetText(("Best %d"):format(Best()))
    if g.state == "ready" then
        infoText:SetText(Settings().spaceToFlap and "Click or press Space to flap" or "Click to flap")
    elseif g.state == "dead" then
        infoText:SetText(("%sScore %d. Click to try again.")
            :format(newBest and "|cffffd100New best!|r " or "", g.score))
    elseif g.state == "over" then
        infoText:SetText(("%sScore %d."):format(newBest and "|cffffd100New best!|r " or "", g.score))
    else
        infoText:SetText("")
    end
    if Settings().debug then
        local a = ns.Art.measuredAspect
        statsText:SetText(("FPS %.0f  loop %.2f ms  seed %d  speed %.0f  flaps %d  tree aspect %s (Sim %.2f)")
            :format(GetFramerate(), cpuMs, g.seed, g.speed, g.flaps,
                a and ("%.3f"):format(a) or "?", g.c.treeAspect))
    else
        statsText:SetText("")
    end
end

------------------------------------------------------------------------ run end
local function RunEnded()
    endAt = GetTime()
    if opts.practice and game.score > ns.db.practiceBest then
        ns.db.practiceBest = game.score
        newBest = true
    elseif opts.best and game.score > opts.best then
        opts.best = game.score
        newBest = true
    end
    ns.Fire("RunEnded", game, opts)
end

local function OnUpdate(_, elapsed)
    local t0 = debugprofilestop and debugprofilestop()
    if elapsed > MAX_ELAPSED then elapsed = MAX_ELAPSED end
    acc = acc + elapsed
    while acc >= Sim.STEP do
        local was = game.state
        Sim.Step(game)
        acc = acc - Sim.STEP
        if was == "play" and game.state == "dead" then RunEnded() end
    end
    Render(acc / Sim.STEP, elapsed)
    if t0 then
        -- Measure the loop (ticket #22: less than 1 ms each frame with the tree pool).
        cpuSum, cpuN = cpuSum + debugprofilestop() - t0, cpuN + 1
        if GetTime() - cpuAt >= 1 then
            cpuMs, cpuSum, cpuN, cpuAt = cpuSum / cpuN, 0, 0, GetTime()
        end
    end
end

local function Press()
    if game.state == "dead" then
        if GetTime() - endAt > RETRY_DELAY then NewRun() end
        return
    end
    Sim.Flap(game)
end
Window.Press = Press

------------------------------------------------------------------------ keyboard
-- Space flaps only while the window shows and the setting is on (ticket #4).
-- All other keys go to the game. Never change the keyboard in combat.
local function ApplyKeyboard()
    if not frame or InCombatLockdown() then return end
    frame:EnableKeyboard(Settings().spaceToFlap and true or false)
    frame:SetPropagateKeyboardInput(true)
end
Window.ApplyKeyboard = ApplyKeyboard

local function OnKeyDown(f, key)
    if InCombatLockdown() then return end
    if key == "SPACE" and Settings().spaceToFlap then
        f:SetPropagateKeyboardInput(false)
        Press()
    else
        f:SetPropagateKeyboardInput(true)
    end
end

local function OnKeyUp(f, key)
    if key == "SPACE" and not InCombatLockdown() then f:SetPropagateKeyboardInput(true) end
end

-- PLAYER_REGEN_DISABLED fires before the combat lock: give all keys back to the game.
ns.On("PLAYER_REGEN_DISABLED", function()
    if frame then frame:SetPropagateKeyboardInput(true) end
end)
ns.On("PLAYER_REGEN_ENABLED", function() ApplyKeyboard() end)

------------------------------------------------------------------------ position
local function Place()
    local pos = Settings().pos
    frame:ClearAllPoints()
    if pos then
        frame:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

function Window.ResetPosition()
    Settings().pos = nil
    if frame then Place() end
end

------------------------------------------------------------------------ build
local function Build()
    frame = CreateFrame("Frame", "UpdraftFrame", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(W, H)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f) if IsShiftKeyDown() then f:StartMoving() end end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local point, _, _, x, y = f:GetPoint()
        Settings().pos = { point, x, y }
    end)
    Place()
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
    end
    -- Escape closes the window.
    tinsert(UISpecialFrames, "UpdraftFrame")

    titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", 14, -10)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() frame:Hide() end)

    -- Opens the leaderboard side panel when the player closed it (ticket #13).
    boardButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    boardButton:SetSize(80, 20)
    boardButton:SetPoint("BOTTOMRIGHT", -10, 8)
    boardButton:SetText("Leaderboard")
    boardButton:SetScript("OnClick", function() ns.Fire("BoardToggled") end)

    bestText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bestText:SetPoint("TOPRIGHT", -36, -10)

    field = CreateFrame("Frame", nil, frame)
    field:SetSize(FW, FH)
    field:SetPoint("TOP", 0, FIELD_TOP)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    -- Native art (ticket #19): sky, clouds, tree pool and the taxi model. The texts
    -- go on a layer above all art.
    local textLayer = ns.Art.Build(field)

    local ground = textLayer:CreateTexture(nil, "OVERLAY")
    ground:SetColorTexture(0.45, 0.3, 0.15, 1)
    ground:SetPoint("BOTTOMLEFT")
    ground:SetPoint("BOTTOMRIGHT")
    ground:SetHeight(2)

    scoreText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    scoreText:SetPoint("TOP", 0, -8)
    infoText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    infoText:SetPoint("CENTER", 0, 40)
    statsText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statsText:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 2, -8)
    statsText:SetJustifyH("LEFT")

    -- Mouse: a click in the play field is one flap. It always works.
    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then Press() end
    end)

    frame:SetScript("OnKeyDown", OnKeyDown)
    frame:SetScript("OnKeyUp", OnKeyUp)
    frame:SetScript("OnShow", function(f)
        ApplyKeyboard()
        f:SetScript("OnUpdate", OnUpdate)
        ns.Fire("WindowShown")
    end)
    frame:SetScript("OnHide", function(f)
        f:SetScript("OnUpdate", nil)
        if not InCombatLockdown() then f:SetPropagateKeyboardInput(true) end
        ns.Fire("WindowHidden")
    end)
    frame:Hide()
end

------------------------------------------------------------------------ API
-- Open the window and start a new run.
-- o.title: text at the top. o.seed: course seed (nil = random course).
-- o.practice: the score is a practice score. o.best: best score to show (route mode).
-- o.route: the route key (route mode). The score counts for the route.
function Window.Open(o)
    opts = o or { title = "Practice", practice = true }
    if not frame then Build() end
    titleText:SetText(opts.title or "")
    NewRun()
    Render(0)
    openedAt = openedAt + 1
    frame:Show()
    ns.Fire("WindowOpened", opts)
end

-- A number that changes each time the window opens a new game.
function Window.OpenedAt() return openedAt end

-- The route key of the open game, or nil (practice).
function Window.Route() return frame and frame:IsShown() and opts and opts.route or nil end

-- Show the "Leaderboard" button only when the side panel is closed.
function Window.SetBoardButton(show)
    if boardButton then
        if show then boardButton:Show() else boardButton:Hide() end
    end
end

-- Stop the run, for example at landing. The window stays open.
function Window.Stop()
    if not game then return end
    local was = game.state
    Sim.Stop(game)
    if was == "play" then RunEnded() end
end

-- The window frame. It is made (hidden) when it does not exist yet. The side panel
-- attaches to it, also when only the panel shows (/ff board).
function Window.Ensure()
    if not frame then Build() end
    return frame
end

function Window.Close()
    if frame then frame:Hide() end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

-- For the tests and the debug command.
function Window.Game() return game end
function Window.Frame() return frame, field end

------------------------------------------------------------------------ commands
ns.Command("play", function()
    -- In a flight: play the route. On the ground: practice mode, random course,
    -- the score does not count (plan 5.9).
    if ns.Flight and ns.Flight.OpenGame() then return end
    Window.Open({ title = "Practice", practice = true })
end, "play (in a flight: the route; on the ground: practice, the score does not count)")

ns.Command("space", function(arg)
    local s = Settings()
    if arg == "on" then s.spaceToFlap = true
    elseif arg == "off" then s.spaceToFlap = false
    else s.spaceToFlap = not s.spaceToFlap end
    ApplyKeyboard()
    ns.Print("Space to flap: %s", s.spaceToFlap and "on" or "off")
end, "on|off - Space flaps while the window shows (the mouse always works)")

ns.Command("reset", function()
    Window.ResetPosition()
    ns.Print("Window position reset to the center of the screen.")
end, "move the window back to the center of the screen")
