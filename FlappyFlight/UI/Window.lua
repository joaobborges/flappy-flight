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
local POOL = 8                 -- pipe pairs in the texture pool (plan 5.6)
local RETRY_DELAY = 0.5        -- a late click after a crash does not skip the result
local MAX_ELAPSED = 0.25       -- after a hitch, do not run too many steps

local frame, field, bird, scoreText, titleText, bestText, infoText, statsText
local pipeTex = {}
local game, opts
local acc, endAt, openedAt = 0, 0, 0
local boardButton
local newBest = false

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
end

------------------------------------------------------------------------ render
local function Render(alpha)
    local g, c = game, game.c
    local y = g.prevY + (g.y - g.prevY) * alpha
    local scroll = g.prevScroll + (g.scroll - g.prevScroll) * alpha
    bird:ClearAllPoints()
    bird:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", c.birdX, y - c.birdSize / 2)
    if bird.SetRotation then bird:SetRotation(math.max(-1.2, math.min(0.5, g.vy / 800))) end
    for i = 1, POOL do
        local p, top, bot = g.pipes[i], pipeTex[i].top, pipeTex[i].bot
        local x = p and (p.wx - scroll)
        if p and x < FW and x + c.pipeW > 0 then
            local x1, x2 = math.max(0, x), math.min(FW, x + c.pipeW)
            local gapLo, gapHi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
            bot:ClearAllPoints()
            bot:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x1, 0)
            bot:SetSize(x2 - x1, math.max(1, gapLo))
            bot:Show()
            top:ClearAllPoints()
            top:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x1, gapHi)
            top:SetSize(x2 - x1, math.max(1, FH - gapHi))
            top:Show()
        else
            top:Hide()
            bot:Hide()
        end
    end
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
        statsText:SetText(("FPS %.0f  seed %d  speed %.0f  time %.1f s  flaps %d")
            :format(GetFramerate(), g.seed, g.speed, g.time, g.flaps))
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
    if elapsed > MAX_ELAPSED then elapsed = MAX_ELAPSED end
    acc = acc + elapsed
    while acc >= Sim.STEP do
        local was = game.state
        Sim.Step(game)
        acc = acc - Sim.STEP
        if was == "play" and game.state == "dead" then RunEnded() end
    end
    Render(acc / Sim.STEP)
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
    frame = CreateFrame("Frame", "FlappyFlightFrame", UIParent,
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
    tinsert(UISpecialFrames, "FlappyFlightFrame")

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
    local sky = field:CreateTexture(nil, "BACKGROUND")
    sky:SetAllPoints()
    sky:SetColorTexture(0.25, 0.45, 0.7, 1)

    for i = 1, POOL do
        local top = field:CreateTexture(nil, "ARTWORK")
        top:SetColorTexture(0.2, 0.65, 0.2, 1)
        local bot = field:CreateTexture(nil, "ARTWORK")
        bot:SetColorTexture(0.2, 0.65, 0.2, 1)
        pipeTex[i] = { top = top, bot = bot }
    end

    -- v1 visuals: WoW interface textures (decision D12). Custom art is phase 4.
    bird = field:CreateTexture(nil, "OVERLAY")
    bird:SetSize(Sim.COURSE.birdSize, Sim.COURSE.birdSize)
    bird:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_Bronze")
    bird:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local ground = field:CreateTexture(nil, "OVERLAY")
    ground:SetColorTexture(0.45, 0.3, 0.15, 1)
    ground:SetPoint("BOTTOMLEFT")
    ground:SetPoint("BOTTOMRIGHT")
    ground:SetHeight(2)

    scoreText = field:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    scoreText:SetPoint("TOP", 0, -8)
    infoText = field:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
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
-- PROTOTYPE (ticket #19, branch prototype/native-art): UI/ArtPrototype.lua changes these.
function Window.Parts() return bird, pipeTex end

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
