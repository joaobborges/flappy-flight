-- Native WoW art in the play field (ticket #19, variant D): the login-screen sky with
-- clouds, the taxi gryphon or wind rider model, and real tree models in place of pipes.
-- Performance rule (Joao): a fixed pool of tree frames is made one time, and the tree
-- model loads into each frame one time. The game loop only moves and resizes frames.
-- Draw order: sky (BACKGROUND) < trees (+2) < bird (+5) < texts (+8).

local _, ns = ...
local Sim = ns.Sim

local Art = {}
ns.Art = Art

local TAXI = { Alliance = 1149, Horde = 295 } -- taxi gryphon, taxi wind rider (display IDs)
local TREE_FILE = 189927 -- world/azeroth/elwynn/passivedoodads/trees/elwynntreecanopy01.m2
local SKY_FILE = 131945  -- interface/glues/models/ui_human/mm_sky_02.blp
local CLOUD_FILE = 131944 -- interface/glues/models/ui_human/mm_clouds_03.blp
local CLOUD_SPEED = 0.01  -- texture widths per second
local PAIRS = 8           -- tree pairs in the pool: 16 ModelScenes
local FOV = 0.5           -- camera field of view of each tree scene
local ANIM_DEATH = 1
local FLY_ANIMS = { 135, 548, 5, 0 } -- Fly, FlyIdle, Run, Stand: the first that the model has
local PITCH_UP, PITCH_DOWN = math.rad(25), math.rad(40) -- ticket #22: tilt with the speed
local PITCH_SCALE = 700   -- vertical speed (px/s) for 1 radian of tilt
-- The camera looks along -X, so the right side of the screen is +Y: yaw pi/2 faces it.
local BIRD_YAW = math.pi / 2

local field, sky, clouds, bird, textLayer
local birdBox = false
local showBoxes = false -- /ff boxes: show the hit shapes (debug)
local scenes = {}
local cloudOffset, lastState = 0, nil

Art.measuredAspect = nil -- model width / height that the game measured (for /ff debug)

------------------------------------------------------------------------ trees
-- Model box in model units: width (screen X), depth, height.
local function ModelBox(actor)
    local x1, y1, z1, x2, y2, z2 = actor:GetActiveBoundingBox()
    if not z2 or z2 - z1 <= 0 then return nil end
    return y2 - y1, x2 - x1, z2 - z1
end

-- Camera distance so that the model height fills the frame height. Set one time.
local function FrameCamera(sc)
    local w, depth, h = ModelBox(sc.actor)
    if not w then return false end
    sc:SetCameraPosition((h / 2) / math.tan(FOV / 2) + depth / 2, 0, 0)
    sc:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
    sc.actor:SetPosition(0, 0, 0)
    sc.actor:SetRoll(sc.upsideDown and math.pi or 0)
    return true, w / h
end

-- The model loads some frames after SetModelByFileID: try again for 5 s.
local function FitCameras(tries)
    local ok, aspect = FrameCamera(scenes[1])
    if not ok then
        if tries < 20 then C_Timer.After(0.25, function() FitCameras(tries + 1) end) end
        return
    end
    Art.measuredAspect = aspect
    for i = 2, #scenes do FrameCamera(scenes[i]) end
end

local function NewScene(i)
    local sc = CreateFrame("ModelScene", nil, field)
    sc:SetFrameLevel(field:GetFrameLevel() + 2)
    sc:SetCameraFieldOfView(FOV)
    sc:SetCameraNearClip(0.1)
    sc:SetCameraFarClip(2000)
    sc:SetLightVisible(true)
    sc:SetLightDirection(-0.5, 0.3, -0.8)
    sc:SetLightAmbientColor(0.7, 0.7, 0.7)
    sc:SetLightDiffuseColor(0.8, 0.8, 0.8)
    sc.actor = sc:CreateActor()
    sc.actor:SetUseCenterForOrigin(true, true, true)
    sc.actor:SetModelByFileID(TREE_FILE) -- one time only
    sc.upsideDown = (i % 2 == 0)
    sc.on, sc.box = false, false
    sc:Hide()
    return sc
end

------------------------------------------------------------------------ hit shapes
-- /ff boxes: red shapes = Sim.TreeShape. Made the first time the command runs, never in
-- the game loop when the command is off.
local function Part(box, round)
    local t = box:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0, 0, 0.35)
    if round then
        local m = box:CreateMaskTexture()
        m:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
    end
    return t
end

local function NewBox()
    local box = CreateFrame("Frame", nil, field)
    box:SetAllPoints()
    box:SetFrameLevel(field:GetFrameLevel() + 6)
    box.parts = { Part(box), Part(box), Part(box), Part(box, true), Part(box, true),
        Part(box, true), Part(box, true) }
    return box
end

local function R(t, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x, y)
    t:SetSize(math.max(1, w), math.max(1, h))
end

-- Draw the shape of one tree. x: center. y: bottom of the frame. h: height. dir: 1 = bottom tree.
local function DrawShape(box, x, y, h, dir)
    local cw, ch, Rr, tw = Sim.TreeShape(Sim.COURSE, h)
    local tip = dir == 1 and y + h or y
    local c1 = dir == 1 and tip - ch or tip -- crown bottom
    local p = box.parts
    R(p[1], x - cw / 2 + Rr, c1, cw - 2 * Rr, ch)
    R(p[2], x - cw / 2, c1 + Rr, cw, ch - 2 * Rr)
    local t1 = dir == 1 and y or c1 + ch
    R(p[3], x - tw / 2, t1, tw, h - ch)
    R(p[4], x - cw / 2, c1, 2 * Rr, 2 * Rr)
    R(p[5], x + cw / 2 - 2 * Rr, c1, 2 * Rr, 2 * Rr)
    R(p[6], x - cw / 2, c1 + ch - 2 * Rr, 2 * Rr, 2 * Rr)
    R(p[7], x + cw / 2 - 2 * Rr, c1 + ch - 2 * Rr, 2 * Rr, 2 * Rr)
    box:Show()
end

function Art.ToggleBoxes()
    showBoxes = not showBoxes
    for _, sc in ipairs(scenes) do
        if showBoxes and not sc.box then sc.box = NewBox() end
        if sc.box then sc.box:Hide() end
    end
    if showBoxes and not birdBox then
        birdBox = CreateFrame("Frame", nil, field)
        birdBox:SetFrameLevel(field:GetFrameLevel() + 6)
        birdBox.dot = Part(birdBox, true)
        birdBox.dot:SetAllPoints()
    end
    if birdBox then birdBox:SetShown(showBoxes) end
    return showBoxes
end

-- Place one tree frame. x: tree center on the field. y: bottom. h: height. dir: 1 = bottom tree.
local function Place(sc, x, y, h, w, dir)
    if h < 4 then
        if sc.on then sc:Hide(); sc.on = false end
        if sc.box then sc.box:Hide() end
        return
    end
    if showBoxes then DrawShape(sc.box, x, y, h, dir) end
    sc:ClearAllPoints()
    sc:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", x - w / 2, y)
    sc:SetSize(w, h)
    if not sc.on then sc:Show(); sc.on = true end
end

local function HideTree(sc)
    if sc.on then sc:Hide(); sc.on = false end
    if sc.box then sc.box:Hide() end
end

local function UpdateTrees(g, scroll)
    local c, FW, FH = g.c, Sim.FIELD_W, Sim.FIELD_H
    for i = 1, PAIRS do
        local p = g.pipes[i]
        local bot, top = scenes[i * 2 - 1], scenes[i * 2]
        local x = p and (Sim.CenterX(g, p) - scroll)
        if p and x - p.halfW < FW and x + p.halfW > 0 then
            local lo, hi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
            Place(bot, x, 0, lo, lo * c.treeAspect, 1)
            Place(top, x, hi, FH - hi, (FH - hi) * c.treeAspect, -1)
        else
            HideTree(bot)
            HideTree(top)
        end
    end
end

------------------------------------------------------------------------ bird
local function FlyAnim(a)
    for _, id in ipairs(FLY_ANIMS) do
        if not a.HasAnimation or a:HasAnimation(id) then return id end
    end
    return 0
end

-- The bird is an actor in a ModelScene, like the trees. The actor is centered on its
-- model box, and the camera fits the box one time, so the model draws on its hit
-- circle (Joao 11:42: the PlayerModel drew the gryphon beside its hit circle).
local BIRD_FRAME = 40 -- px: the model box fits in this square
local function FitBird(tries)
    local w, depth, h = ModelBox(bird.actor)
    if not w then
        if tries < 20 then C_Timer.After(0.25, function() FitBird(tries + 1) end) end
        return
    end
    local size = math.max(w, h, depth)
    bird:SetCameraPosition((size / 2) / math.tan(FOV / 2) + size / 2, 0, 0)
    bird:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
    bird.actor:SetPosition(0, 0, 0)
end

local function SetBirdModel()
    local display = TAXI[UnitFactionGroup("player")] or TAXI.Alliance
    if bird.display == display then return end
    bird.display = display
    bird.actor:SetModelByCreatureDisplayID(display)
    bird.actor:SetYaw(BIRD_YAW) -- face the right side of the screen
    bird.anim = -1
    FitBird(0)
end

local function Animate(id)
    if bird.anim ~= id then
        bird.anim = id
        bird.actor:SetAnimation(id)
    end
end

------------------------------------------------------------------------ API
-- Make all art in the play field one time. Returns the text layer (above all art).
function Art.Build(f)
    field = f
    sky = field:CreateTexture(nil, "BACKGROUND", nil, 0)
    sky:SetAllPoints()
    sky:SetTexture(SKY_FILE)
    clouds = field:CreateTexture(nil, "BACKGROUND", nil, 2)
    clouds:SetAllPoints()
    clouds:SetTexture(CLOUD_FILE, "REPEAT", "CLAMP")

    for i = 1, PAIRS * 2 do scenes[i] = NewScene(i) end
    FitCameras(0)

    bird = CreateFrame("ModelScene", nil, field)
    bird:SetSize(BIRD_FRAME, BIRD_FRAME)
    bird:SetFrameLevel(field:GetFrameLevel() + 5)
    bird:SetCameraFieldOfView(FOV)
    bird:SetCameraNearClip(0.1)
    bird:SetCameraFarClip(2000)
    bird:SetLightVisible(true)
    bird:SetLightDirection(-0.5, 0.3, -0.8)
    bird:SetLightAmbientColor(0.7, 0.7, 0.7)
    bird:SetLightDiffuseColor(0.8, 0.8, 0.8)
    bird.actor = bird:CreateActor()
    bird.actor:SetUseCenterForOrigin(true, true, true)
    bird.display, bird.anim = 0, -1

    textLayer = CreateFrame("Frame", nil, field)
    textLayer:SetAllPoints()
    textLayer:SetFrameLevel(field:GetFrameLevel() + 8)
    return textLayer
end

-- A new run: the right model for the faction, the fly animation.
function Art.Reset()
    SetBirdModel()
    lastState = nil
end

-- Draw one frame. g: the game. y, scroll: values between two steps. elapsed: seconds.
function Art.Update(g, y, scroll, elapsed)
    local c = g.c
    bird:ClearAllPoints()
    bird:SetPoint("CENTER", field, "BOTTOMLEFT", c.birdX + c.birdSize / 2, y)
    if showBoxes then
        birdBox:ClearAllPoints()
        birdBox:SetPoint("CENTER", field, "BOTTOMLEFT", c.birdX + c.birdSize / 2, y)
        birdBox:SetSize(c.birdSize, c.birdSize)
    end
    if g.state ~= lastState then
        lastState = g.state
        Animate(g.state == "dead" and ANIM_DEATH or FlyAnim(bird.actor))
    end
    if g.state == "play" then
        bird.actor:SetPitch(math.max(-PITCH_UP, math.min(PITCH_DOWN, -g.vy / PITCH_SCALE)))
    elseif g.state == "ready" then
        bird.actor:SetPitch(0)
    end
    UpdateTrees(g, scroll)
    -- The clouds stop when the run ends (ticket #22).
    if g.state == "ready" or g.state == "play" then
        cloudOffset = (cloudOffset + elapsed * CLOUD_SPEED) % 1
        clouds:SetTexCoord(cloudOffset, cloudOffset + 1, 0, 1)
    end
end

-- For the tests.
function Art.Scenes() return scenes end
function Art.Bird() return bird end

-- Test: turn the bird 180 degrees if it faces the wrong side on this client.
ns.Command("birdflip", function()
    BIRD_YAW = BIRD_YAW + math.pi
    if bird then bird.actor:SetYaw(BIRD_YAW) end
    ns.Print("Bird yaw %.0f degrees.", math.deg(BIRD_YAW) % 360)
end)

ns.Command("boxes", function()
    if not field then ns.Window.Ensure() end
    ns.Print("Hit shapes: %s", Art.ToggleBoxes() and "shown" or "hidden")
end, "show or hide the hit shapes of the trees and the bird (test)")
