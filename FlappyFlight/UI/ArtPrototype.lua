-- PROTOTYPE, THROWAWAY (ticket #19 "Prototype the native WoW art in the game window").
-- Branch prototype/native-art only. It never merges to main.
--
-- Question: which native WoW elements do we use for the art in the game window?
-- Plan: 3 variants (A, B, C) of all elements, switchable with a bar under the game
-- window or with /ff art. Each element (bird, pipes, sky, strip, result) also
-- cycles alone, so Joao can mix (for example the bird of B with the pipes of C).
-- On each switch, the chat shows the element, its ID and if it exists on Forever.
--
-- Commands:
--   /ffart (or /ff art)  show the bar and the current choice
--   /ff art A|B|C        choose a full variant
--   /ff art bird|pipes|sky|strip|result   next option for one element
--   /ff art id <n>       try a creature display ID on the bird
--   /ff art anim <n>     try an animation ID on the bird (fly loop)
--   /ff art face <deg>   turn the bird model
--   /ff art zoom <n>     camera distance scale of the bird model (default 1)
--   /ff art dead         show the result view now (preview)
--   /ff art treeid <n>   try a tree model file ID
--   /ff art treesize <n> tree size factor (default 1)
--   /ff art flip         mirror the tree positions (if trees move the wrong way)
--   /ff art top          upside-down trees at the top on/off
--   /ff art boxes        show the hit boxes under the trees
--   /ff art posmode      if the trees are in the wrong place, try this

local _, ns = ...
local Window, Sim = ns.Window, ns.Sim

local P = {}
local bar, barText, stripFrame, resultFrame, birdModel, skyTex
local mapTex = {}
local stripMarks = {}
local choice = { bird = 1, pipes = 1, sky = 1, strip = 1, result = 1 }
local lastFlaps, lastState, flapUntil = 0, nil, 0
local cpuSum, cpuN, cpuShown = 0, 0, 0
local custom = { display = nil, anim = nil, face = nil, zoom = 1 }

local function Say(msg, ...) ns.Print("|cffff8800[art]|r " .. msg, ...) end

------------------------------------------------------------------------ helpers
local function AtlasExists(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Find mounts in the mount journal by name. Returns { {name, displayID}, ... }.
-- This finds the real IDs on this client: no guessing of IDs.
local journal
local function JournalMounts()
    if journal then return journal end
    journal = { gryphon = {}, wyvern = {} }
    if not (C_MountJournal and C_MountJournal.GetMountIDs) then return journal end
    for _, id in ipairs(C_MountJournal.GetMountIDs()) do
        local name = C_MountJournal.GetMountInfoByID(id)
        local display = C_MountJournal.GetMountInfoExtraByID(id)
        if name and display then
            local key = (name:find("Gryphon") and "gryphon")
                or ((name:find("Wind Rider") or name:find("Wyvern")) and "wyvern")
            if key then table.insert(journal[key], { name = name, display = display, mount = id }) end
        end
    end
    return journal
end

local function Faction()
    return UnitFactionGroup("player") == "Horde" and "wyvern" or "gryphon"
end

------------------------------------------------------------------------ BIRD
-- Taxi models: the creature displays of the flight path mounts (from the
-- TaxiNodes mount creatures). If an ID is wrong, the model is empty: say so.
local TAXI = { gryphon = 1149, wyvern = 295 }

-- Animation candidates. The bar shows which ones the model has (HasAnimation).
local ANIMS = {
    { id = 135, name = "Fly" }, { id = 548, name = "FlyIdle" }, { id = 5, name = "Run" },
    { id = 4, name = "Walk" }, { id = 0, name = "Stand" }, { id = 38, name = "Jump" },
    { id = 37, name = "JumpStart" }, { id = 1, name = "Death" }, { id = 3, name = "Wound" },
}

local BIRDS = {
    { name = "Icon (now)", kind = "icon" },
    { name = "Taxi model (display ID)", kind = "taxi" },
    { name = "Mount journal model", kind = "journal" },
    { name = "Portrait of the taxi model (2D, SetPortraitTexture-like)", kind = "flat" },
}
local journalIndex = 1

local function EnsureModel(field)
    if birdModel then return birdModel end
    birdModel = CreateFrame("PlayerModel", nil, field)
    birdModel:SetSize(64, 64)
    birdModel:SetFrameLevel(field:GetFrameLevel() + 5)
    return birdModel
end

local function BestAnim(m, wanted)
    if wanted then return wanted end
    if not m.HasAnimation then return 135 end
    for _, a in ipairs(ANIMS) do
        if a.id ~= 1 and m:HasAnimation(a.id) then return a.id end
    end
    return 0
end

local function AnimList(m)
    if not m.HasAnimation then return "HasAnimation not on this client" end
    local t = {}
    for _, a in ipairs(ANIMS) do
        if m:HasAnimation(a.id) then t[#t + 1] = a.name .. "=" .. a.id end
    end
    return #t > 0 and table.concat(t, ", ") or "none of the candidates"
end

function P.ApplyBird()
    local bird = Window.Parts()
    local _, field = Window.Frame()
    local opt = BIRDS[choice.bird]
    bird:SetAlpha(1)
    bird:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_Bronze")
    bird:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if birdModel then birdModel:Hide() end
    if opt.kind == "icon" then
        Say("bird: icon texture (now in the add-on)")
        return
    end
    local display, label
    if custom.display then
        display, label = custom.display, "custom ID"
    elseif opt.kind == "journal" then
        local list = JournalMounts()[Faction()]
        local e = list[((journalIndex - 1) % math.max(1, #list)) + 1]
        if not e then
            Say("bird: no %s mount found in the mount journal. Use B or /ff art id.", Faction())
            return
        end
        display, label = e.display, e.name .. " (mountID " .. e.mount .. ", " .. #list .. " found)"
    else
        display, label = TAXI[Faction()], "taxi " .. Faction()
    end
    if opt.kind == "flat" then
        -- 2D: SetPortraitTextureFromCreatureDisplayID exists on mainline clients.
        if SetPortraitTextureFromCreatureDisplayID then
            SetPortraitTextureFromCreatureDisplayID(bird, display)
            bird:SetTexCoord(0, 1, 0, 1)
            Say("bird: 2D portrait of display %d (%s)", display, label)
        else
            Say("bird: SetPortraitTextureFromCreatureDisplayID is NOT on this client")
        end
        return
    end
    local m = EnsureModel(field)
    m:ClearAllPoints()
    m:SetPoint("CENTER", bird, "CENTER", 0, 0)
    m:SetDisplayInfo(display)
    m:SetCamDistanceScale(custom.zoom or 1)
    m:SetFacing(math.rad(custom.face or 90))
    m.flyAnim = BestAnim(m, custom.anim)
    m:SetAnimation(m.flyAnim)
    m:Show()
    bird:SetAlpha(0)
    local file = m.GetModelFileID and m:GetModelFileID()
    Say("bird: display %d (%s), model file %s, fly anim %d", display, label,
        tostring(file or "NONE - wrong ID?"), m.flyAnim)
    -- The model loads one frame later: list the animations after it loads.
    C_Timer.After(0.3, function() if m:IsShown() then Say("bird anims: %s", AnimList(m)) end end)
end

------------------------------------------------------------------------ PIPES
-- Tree models: file IDs from the community listfile (wowdev/wow-listfile).
-- One ModelScene over the field holds all trees (16 actors): cheap.
local PIPES = {
    { name = "Trees: Elwynn canopy", tree = 189927 },   -- world/azeroth/elwynn/.../elwynntreecanopy01.m2
    { name = "Trees: Elwynn pine", tree = 189924 },     -- .../elwynntree01/elwynnpine01.m2
    { name = "Trees: Durotar", tree = 201803 },         -- world/kalimdor/durotar/.../durotartree01.m2
    { name = "Trees: Barrens", tree = 201394 },         -- world/kalimdor/barrens/.../barrenstree01.m2
    { name = "Trees: Feralas", tree = 201935 },         -- world/kalimdor/feralas/.../feralastree01.m2
    { name = "Trees: Duskwood spooky", tree = 189547 }, -- world/azeroth/duskwood/.../duskwoodspookytree01.m2
    { name = "Trees: Stranglethorn", tree = 190316 },   -- .../stranglethorntree01.m2
    { name = "Green color (now)", color = { 0.2, 0.65, 0.2 } },
    { name = "Rock tile", file = "Interface\\FrameGeneral\\UI-Background-Rock" },
    { name = "Marble tile", file = "Interface\\FrameGeneral\\UI-Background-Marble" },
    { name = "Dialog dark tile", file = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark" },
    { name = "Stone pillar (achievement frame)", file = "Interface\\AchievementFrame\\UI-Achievement-Parchment-Horizontal-Desaturated" },
}

------------------------------------------------------------------------ TREES
-- 2D field position -> 3D: camera on +X looks to the origin, Y is right, Z is up.
local trees = { scene = nil, actors = {}, file = nil, flip = 1, mul = 1, topDown = true, div = true }
local CAM_D, FOV = 60, 0.6
local K = 2 * CAM_D * math.tan(FOV / 2) / Sim.FIELD_H -- world units per pixel

local function WY(px) return (px - Sim.FIELD_W / 2) * K * trees.flip end
local function WZ(py) return (py - Sim.FIELD_H / 2) * K end

local function EnsureTrees()
    if trees.scene then return trees.scene end
    local _, field = Window.Frame()
    local sc = CreateFrame("ModelScene", nil, field)
    sc:SetAllPoints()
    sc:SetFrameLevel(field:GetFrameLevel() + 2) -- under the bird model (+5)
    sc:SetCameraPosition(CAM_D, 0, 0)
    sc:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
    sc:SetCameraFieldOfView(FOV)
    if sc.SetCameraNearClip then sc:SetCameraNearClip(0.1) end
    if sc.SetCameraFarClip then sc:SetCameraFarClip(500) end
    if sc.SetLightVisible then sc:SetLightVisible(true) end
    if sc.SetLightDirection then sc:SetLightDirection(-0.5, 0.3, -0.8) end
    if sc.SetLightAmbientColor then sc:SetLightAmbientColor(0.7, 0.7, 0.7) end
    if sc.SetLightDiffuseColor then sc:SetLightDiffuseColor(0.8, 0.8, 0.8) end
    for i = 1, 16 do
        local a = sc:CreateActor()
        a:SetUseCenterForOrigin(false, false, false)
        trees.actors[i] = a
    end
    trees.scene = sc
    return sc
end

-- Model size (model units) after load: width (largest side) and the top Z.
local function TreeSize(a)
    local x1, y1, z1, x2, y2, z2 = a:GetActiveBoundingBox()
    if not z2 or z2 - z1 <= 0 then return nil end
    return math.max(x2 - x1, y2 - y1), z1, z2
end

local function SetTrees(file)
    local sc = EnsureTrees()
    trees.file = file
    for _, a in ipairs(trees.actors) do
        a:SetModelByFileID(file)
        a:SetRoll(0)
        a:Hide()
    end
    sc:Show()
    C_Timer.After(0.5, function()
        local w, z1, z2 = TreeSize(trees.actors[1])
        Say("trees: file %d, model %s", file, w and ("width %.1f height %.1f"):format(w, z2 - z1) or "NONE (not loaded or wrong ID)")
    end)
end

-- Tree hit shape (Sim.lua, PROTOTYPE): crown = pipe width (46) x CROWN_H at the
-- gap, trunk = TRUNK_W wide from the crown to the field edge.
local TRUNK_W, CROWN_H = 12, 56
local TRUNK_FILE = 189933 -- world/azeroth/elwynn/passivedoodads/trees/elwynntreetalltrunk.blp
local trunkTex, boxTex = {}, {}

local function Tex(list, i, layer)
    if list[i] then return list[i] end
    local _, field = Window.Frame()
    local t = field:CreateTexture(nil, layer, nil, 3)
    list[i] = t
    return t
end

local function Rect(t, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", select(2, Window.Frame()), "BOTTOMLEFT", x, y)
    t:SetSize(math.max(1, w), math.max(1, h))
    t:Show()
end

-- Each frame: a tree on each bottom pipe (top of the crown at the gap) and an
-- upside-down tree on each top pipe. The crown is as wide as the pipe.
local function UpdateTrees(g)
    if not (trees.scene and trees.scene:IsShown()) then return end
    local c = g.c
    for i = 1, 8 do
        local p = g.pipes[i]
        local bot, top = trees.actors[i * 2 - 1], trees.actors[i * 2]
        local x = p and (p.wx - g.scroll)
        local w, z1, z2 = TreeSize(bot)
        local tb, tt = Tex(trunkTex, i * 2 - 1, "BORDER"), Tex(trunkTex, i * 2, "BORDER")
        local cb, ct = Tex(boxTex, i * 2 - 1, "OVERLAY"), Tex(boxTex, i * 2, "OVERLAY")
        if p and w and x < Sim.FIELD_W + 80 and x + c.pipeW > -80 then
            local s = c.pipeW * K / w * trees.mul
            local d = trees.div and s or 1 -- does SetScale also scale the position? /ffart posmode
            local cx = x + c.pipeW / 2
            local lo, hi = p.gapY - c.gap / 2, p.gapY + c.gap / 2
            bot:SetScale(s)
            bot:SetPosition(0, WY(cx) / d, (WZ(lo) - z2 * s) / d)
            bot:Show()
            -- Trunk texture under the crown, down to the ground.
            Rect(tb, cx - TRUNK_W / 2, 0, TRUNK_W, lo - CROWN_H / 2)
            if trees.boxes then
                Rect(cb, x, lo - CROWN_H, c.pipeW, CROWN_H)
            else
                cb:Hide()
            end
            if trees.topDown then
                top:SetScale(s)
                top:SetRoll(math.pi)
                top:SetPosition(0, WY(cx) / d, (WZ(hi) + z2 * s) / d)
                top:Show()
                Rect(tt, cx - TRUNK_W / 2, hi + CROWN_H / 2, TRUNK_W, Sim.FIELD_H - hi - CROWN_H / 2)
                if trees.boxes then Rect(ct, x, hi, c.pipeW, CROWN_H) else ct:Hide() end
            else
                top:Hide()
                tt:Hide()
                ct:Hide()
            end
        else
            bot:Hide(); top:Hide(); tb:Hide(); tt:Hide(); cb:Hide(); ct:Hide()
        end
    end
end

local function TreeTextures(on)
    for i = 1, 16 do
        local t = Tex(trunkTex, i, "BORDER")
        t:SetTexture(TRUNK_FILE, "CLAMP", "REPEAT")
        t:SetVertTile(true)
        local b = Tex(boxTex, i, "OVERLAY")
        b:SetColorTexture(1, 0, 0, 0.3)
        if not on then t:Hide(); b:Hide() end
    end
    -- The hit shape in Sim.lua follows the trees only while trees show.
    Sim.COURSE.tree = on or nil
    Sim.COURSE.trunkW, Sim.COURSE.crownH = TRUNK_W, CROWN_H
end

function P.ApplyPipes()
    local _, pipeTex = Window.Parts()
    local opt = PIPES[choice.pipes]
    if trees.scene then trees.scene:Hide() end
    TreeTextures(opt.tree and true or false)
    if opt.tree then
        -- The pipe boxes hide: the trunk textures and the tree models replace them.
        for _, pair in ipairs(pipeTex) do
            for _, t in pairs(pair) do t:SetColorTexture(0, 0, 0, 0) end
        end
        SetTrees(trees.custom or opt.tree)
        Say("pipes: %s (file %d). Hit shape: crown %d x %d, trunk %d wide. /ffart boxes shows the crown boxes.",
            opt.name, trees.custom or opt.tree, Sim.COURSE.pipeW, CROWN_H, TRUNK_W)
        return
    end
    for _, pair in ipairs(pipeTex) do
        for _, t in pairs(pair) do
            if opt.color then
                t:SetColorTexture(opt.color[1], opt.color[2], opt.color[3], 1)
            else
                t:SetTexture(opt.file, "REPEAT", "REPEAT")
                t:SetHorizTile(true)
                t:SetVertTile(true)
                t:SetVertexColor(1, 1, 1, 1)
            end
        end
    end
    Say("pipes: %s %s", opt.name, opt.file or "")
end

------------------------------------------------------------------------ SKY
-- Sky images: file IDs from the community listfile. Clouds scroll slowly.
local SKIES = {
    { name = "Login sky, human (+ clouds)", kind = "image", file = 131945, clouds = 131944 }, -- glues/models/ui_human/mm_sky_02, mm_clouds_03
    { name = "Login sky, orc (+ clouds)", kind = "image", file = 132001, clouds = 132000 },   -- ui_orc/mm_orc_sky_01, mm_orc_clouds_01
    { name = "Login sky, tauren (+ clouds)", kind = "image", file = 132045, clouds = 132038 }, -- ui_tauren/sky1, clouds
    { name = "Login sky, main menu (+ clouds)", kind = "image", file = 131965, clouds = 131964 }, -- ui_mainmenu/mm_sky_01, mm_clouds_01
    { name = "Loading screen Forever, Eastern Kingdoms", kind = "image", file = 7963776, crop = true }, -- camelot160/main/loadscreen_camelot_easternkingdom
    { name = "Loading screen Forever, Kalimdor", kind = "image", file = 7963779, crop = true },
    { name = "Loading screen classic wide, Eastern Kingdoms", kind = "image", file = 343001, crop = true },
    { name = "Loading screen classic wide, Kalimdor", kind = "image", file = 343002, crop = true },
    { name = "Blue color (now)", kind = "color" },
    { name = "Gradient sky (SetGradient)", kind = "gradient" },
    { name = "Map art of the current zone", kind = "map", level = "zone" },
    { name = "Map art of the continent", kind = "map", level = "continent" },
}

local cloudTex, cloudSpeed = nil, 0
local function HideMap()
    for _, t in ipairs(mapTex) do t:Hide() end
    if cloudTex then cloudTex:Hide() end
    cloudSpeed = 0
end

local function MapID(level)
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if level == "continent" then
        while id do
            local info = C_Map.GetMapInfo(id)
            if not info or info.mapType <= 2 then break end -- 2 = continent
            id = info.parentMapID
        end
    end
    return id
end

local function ShowMap(field, level)
    local id = MapID(level)
    local layers = id and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(id)
    local files = id and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(id, 1)
    if not (layers and layers[1] and files and #files > 0) then
        Say("sky: no map art for map %s", tostring(id))
        return false
    end
    local L = layers[1]
    local cols = math.ceil(L.layerWidth / L.tileWidth)
    local scale = Sim.FIELD_W / L.layerWidth
    local tw, th = L.tileWidth * scale, L.tileHeight * scale
    -- Show the middle band of the map in the field.
    local yOff = (L.layerHeight * scale - Sim.FIELD_H) / 2
    for i, file in ipairs(files) do
        local t = mapTex[i]
        if not t then
            t = field:CreateTexture(nil, "BACKGROUND", nil, 1)
            mapTex[i] = t
        end
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        t:SetTexture(file)
        t:SetSize(tw, th)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", field, "TOPLEFT", col * tw, -row * th + yOff)
        t:SetVertexColor(0.75, 0.75, 0.75) -- a bit darker: pipes and bird stay clear
        t:Show()
    end
    for i = #files + 1, #mapTex do mapTex[i]:Hide() end
    local info = C_Map.GetMapInfo(id)
    Say("sky: map art of %s (mapID %d, %d tiles of %dx%d)", info and info.name or "?", id,
        #files, L.tileWidth, L.tileHeight)
    return true
end

function P.ApplySky()
    local _, field = Window.Frame()
    if not skyTex then
        -- The window's own sky is the first BACKGROUND texture of the field.
        for _, r in ipairs({ field:GetRegions() }) do
            if r.GetDrawLayer and r:GetDrawLayer() == "BACKGROUND" then skyTex = r break end
        end
        if not skyTex then -- not found: put our own sky over it
            skyTex = field:CreateTexture(nil, "BACKGROUND", nil, 0)
            skyTex:SetAllPoints()
        end
    end
    local opt = SKIES[choice.sky]
    HideMap()
    skyTex:SetColorTexture(0.25, 0.45, 0.7, 1)
    skyTex:SetTexCoord(0, 1, 0, 1)
    if opt.kind == "image" then
        skyTex:SetTexture(opt.file)
        local c = CreateColor(1, 1, 1, 1)
        skyTex:SetGradient("VERTICAL", c, c)
        if opt.crop then
            -- Field is 480 x 280 (1.71:1). Cut a band from the middle of the image.
            skyTex:SetTexCoord(0, 1, 0.12, 0.88)
        end
        if opt.clouds then
            if not cloudTex then
                cloudTex = field:CreateTexture(nil, "BACKGROUND", nil, 2)
                cloudTex:SetAllPoints()
            end
            cloudTex:SetTexture(opt.clouds, "REPEAT", "CLAMP")
            cloudTex:Show()
            cloudSpeed = 0.01 -- texture widths per second
        end
        Say("sky: %s (file %d%s)", opt.name, opt.file, opt.clouds and (", clouds " .. opt.clouds) or "")
    elseif opt.kind == "gradient" then
        skyTex:SetColorTexture(1, 1, 1, 1)
        skyTex:SetGradient("VERTICAL", CreateColor(0.55, 0.75, 0.95, 1), CreateColor(0.1, 0.2, 0.45, 1))
        Say("sky: gradient")
    elseif opt.kind == "map" then
        ShowMap(field, opt.level)
    else
        local c = CreateColor(0.25, 0.45, 0.7, 1)
        skyTex:SetColorTexture(1, 1, 1, 1)
        skyTex:SetGradient("VERTICAL", c, c) -- clear an old gradient
        Say("sky: blue color")
    end
end

------------------------------------------------------------------------ STRIP
-- Guild race strip at the bottom (ticket #25). Fake guild bests for the preview.
local FAKE = {
    { name = "Thrall", class = "SHAMAN", score = 4 },
    { name = "Jaina", class = "MAGE", score = 11 },
    { name = "Rexxar", class = "HUNTER", score = 19 },
    { name = "Valeera", class = "ROGUE", score = 27 },
}
local STRIPS = {
    { name = "Class circles (UI-Classes-Circles)", kind = "circles" },
    { name = "Class icon atlases (classicon-<class>)", kind = "atlas" },
    { name = "Faction flags", kind = "flag" },
}
local FLAG_ATLAS = { "Alliance_Banner_Small", "Horde_Banner_Small", "poi-alliance", "poi-horde" }
local FLAG_FILE = "Interface\\WorldStateFrame\\%sFlag"

local function EnsureStrip()
    if stripFrame then return stripFrame end
    local frame, field = Window.Frame()
    stripFrame = CreateFrame("Frame", nil, frame)
    stripFrame:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -2)
    stripFrame:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 0, -2)
    stripFrame:SetHeight(18)
    local bg = stripFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    stripFrame.me = stripFrame:CreateTexture(nil, "OVERLAY")
    stripFrame.me:SetSize(16, 16)
    for i, f in ipairs(FAKE) do
        local t = stripFrame:CreateTexture(nil, "ARTWORK")
        t:SetSize(16, 16)
        stripMarks[i] = t
        t.data = f
    end
    return stripFrame
end

local function SetClass(t, class, kind)
    if kind == "atlas" and AtlasExists("classicon-" .. class:lower()) then
        t:SetAtlas("classicon-" .. class:lower())
        return "atlas classicon-" .. class:lower()
    end
    t:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if c then t:SetTexCoord(c[1], c[2], c[3], c[4]) end
    return kind == "atlas" and "atlas MISSING, fallback circles" or "UI-Classes-Circles"
end

function P.ApplyStrip()
    EnsureStrip():Show()
    local opt = STRIPS[choice.strip]
    local used = ""
    for _, t in ipairs(stripMarks) do
        t:SetTexCoord(0, 1, 0, 1)
        if opt.kind == "flag" then
            local faction = UnitFactionGroup("player") or "Alliance"
            local atlas = faction == "Horde" and FLAG_ATLAS[2] or FLAG_ATLAS[1]
            if AtlasExists(atlas) then
                t:SetAtlas(atlas)
                used = "atlas " .. atlas
            else
                t:SetTexture(FLAG_FILE:format(faction))
                used = "file " .. FLAG_FILE:format(faction) .. " (atlas missing)"
            end
        else
            used = SetClass(t, t.data.class, opt.kind)
        end
    end
    local _, class = UnitClass("player")
    SetClass(stripFrame.me, class or "WARRIOR", "circles")
    Say("strip: %s (%s)", opt.name, used)
end

-- Move the marks: position = guild best score / 30 pipes (fake scale).
local function UpdateStrip(g)
    if not stripFrame or not stripFrame:IsShown() then return end
    local w = stripFrame:GetWidth() - 16
    for _, t in ipairs(stripMarks) do
        t:ClearAllPoints()
        t:SetPoint("LEFT", stripFrame, "LEFT", math.min(1, t.data.score / 30) * w, 0)
        t:SetDesaturated(g.score > t.data.score) -- passed: grey
    end
    stripFrame.me:ClearAllPoints()
    stripFrame.me:SetPoint("LEFT", stripFrame, "LEFT", math.min(1, g.score / 30) * w, 0)
end

------------------------------------------------------------------------ RESULT
local RESULTS = {
    { name = "2D portrait (SetPortraitTexture)", kind = "portrait" },
    { name = "3D character model (PlayerModel:SetUnit)", kind = "model" },
    { name = "3D character, portrait camera (SetPortraitZoom 1)", kind = "zoom" },
}

local function EnsureResult()
    if resultFrame then return resultFrame end
    local _, field = Window.Frame()
    local r = CreateFrame("Frame", nil, field)
    r:SetAllPoints()
    r:SetFrameLevel(field:GetFrameLevel() + 10)
    local bg = r:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    r.portrait = r:CreateTexture(nil, "ARTWORK")
    r.portrait:SetSize(96, 96)
    r.portrait:SetPoint("LEFT", 60, 0)
    r.ring = r:CreateTexture(nil, "OVERLAY")
    r.ring:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-PortraitRing") -- may not exist
    r.ring:SetAllPoints(r.portrait)
    r.model = CreateFrame("PlayerModel", nil, r)
    r.model:SetSize(140, 200)
    r.model:SetPoint("LEFT", 40, 0)
    r.score = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    r.score:SetPoint("LEFT", 220, 30)
    r.best = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    r.best:SetPoint("TOPLEFT", r.score, "BOTTOMLEFT", 0, -10)
    r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.rank:SetPoint("TOPLEFT", r.best, "BOTTOMLEFT", 0, -6)
    r:Hide()
    resultFrame = r
    return r
end

function P.ShowResult(g)
    local r = EnsureResult()
    local opt = RESULTS[choice.result]
    r.portrait:Hide()
    r.ring:Hide()
    r.model:Hide()
    if opt.kind == "portrait" then
        SetPortraitTexture(r.portrait, "player")
        r.portrait:Show()
        r.ring:Show()
    else
        r.model:SetUnit("player")
        r.model:SetPortraitZoom(opt.kind == "zoom" and 1 or 0)
        r.model:SetAnimation(opt.kind == "zoom" and 0 or 1) -- 1 = Death, for the crash
        r.model:Show()
    end
    r.score:SetText(("Run %d"):format(g and g.score or 12))
    r.best:SetText(("Route best %d"):format(math.max(g and g.score or 0, 19)))
    r.rank:SetText("3rd in the guild on this route (preview text)")
    r:Show()
end

function P.ApplyResult()
    Say("result: %s (shows at a crash, or /ff art dead)", RESULTS[choice.result].name)
    if resultFrame and resultFrame:IsShown() then P.ShowResult(Window.Game()) end
end

------------------------------------------------------------------------ loop
-- Our own OnUpdate, only while the game window shows. It measures its own CPU.
local function Tick()
    local g = Window.Game()
    if not g then return end
    local t0 = debugprofilestop()
    if birdModel and birdModel:IsShown() then
        if g.flaps ~= lastFlaps then
            lastFlaps = g.flaps
            flapUntil = GetTime() + 0.25
            if birdModel:HasAnimation(38) then birdModel:SetAnimation(38) end
        elseif flapUntil > 0 and GetTime() > flapUntil then
            flapUntil = 0
            birdModel:SetAnimation(birdModel.flyAnim)
        end
        if birdModel.SetPitch then birdModel:SetPitch(math.max(-0.6, math.min(0.6, -g.vy / 1200))) end
    end
    if g.state ~= lastState then
        if g.state == "dead" or g.state == "over" then
            if birdModel and birdModel:IsShown() then birdModel:SetAnimation(1) end
            C_Timer.After(0.6, function() if Window.Game() == g and g.state ~= "play" then P.ShowResult(g) end end)
        elseif resultFrame then
            resultFrame:Hide()
            if birdModel and birdModel:IsShown() then birdModel:SetAnimation(birdModel.flyAnim) end
        end
        lastState = g.state
    end
    UpdateStrip(g)
    UpdateTrees(g)
    if cloudSpeed > 0 and cloudTex then
        local o = (GetTime() * cloudSpeed) % 1
        cloudTex:SetTexCoord(o, o + 1, 0, 1)
    end
    cpuSum, cpuN = cpuSum + (debugprofilestop() - t0), cpuN + 1
    if GetTime() - cpuShown > 1 and barText then
        cpuShown = GetTime()
        P.UpdateBar(cpuSum / math.max(1, cpuN))
        cpuSum, cpuN = 0, 0
    end
end

------------------------------------------------------------------------ bar
local ORDER = { "bird", "pipes", "sky", "strip", "result" }
local LISTS = { bird = BIRDS, pipes = PIPES, sky = SKIES, strip = STRIPS, result = RESULTS }
local APPLY = { bird = "ApplyBird", pipes = "ApplyPipes", sky = "ApplySky", strip = "ApplyStrip", result = "ApplyResult" }
local VARIANTS = {
    A = { bird = 2, pipes = 9, sky = 10, strip = 1, result = 1 }, -- taxi model, rock, gradient, circles, 2D portrait
    B = { bird = 3, pipes = 10, sky = 11, strip = 2, result = 2 }, -- journal model, marble, zone map, atlases, 3D
    C = { bird = 4, pipes = 11, sky = 12, strip = 3, result = 3 }, -- 2D bird, dark tile, continent map, flags, 3D zoom
    D = { bird = 2, pipes = 1, sky = 1, strip = 1, result = 1 }, -- Joao 10:55: A + trees + better sky
}
local variantKeys = { "D", "A", "B", "C" }
local variant = "D"

function P.UpdateBar(cpu)
    local t = { ("|cffffd100Variant %s|r"):format(variant) }
    for _, k in ipairs(ORDER) do t[#t + 1] = ("%s: %s"):format(k, LISTS[k][choice[k]].name) end
    if cpu then t[#t + 1] = ("prototype CPU %.3f ms/frame, FPS %.0f"):format(cpu, GetFramerate()) end
    barText:SetText(table.concat(t, "\n"))
end

-- A failed element prints its error and does not stop the others (PROTOTYPE).
local function Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then Say("|cffff4040error|r %s", tostring(err)) end
end

local function ApplyAll()
    for _, k in ipairs(ORDER) do Try(P[APPLY[k]]) end
    Try(P.UpdateBar)
end

local function SetVariant(key)
    variant = key
    for k, v in pairs(VARIANTS[key]) do choice[k] = v end
    custom.display = nil
    ApplyAll()
end

local function Cycle(dir)
    local i = 1
    for n, k in ipairs(variantKeys) do if k == variant then i = n end end
    SetVariant(variantKeys[(i - 1 + dir) % #variantKeys + 1])
end

local function EnsureBar()
    if bar then return end
    local frame = Window.Ensure()
    bar = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetSize(420, 100)
    bar:SetPoint("TOP", frame, "BOTTOM", 0, -6)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        bar:SetBackdropColor(0.15, 0.05, 0, 0.9)
        bar:SetBackdropBorderColor(1, 0.5, 0, 1)
    end
    barText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barText:SetPoint("TOPLEFT", 36, -6)
    barText:SetPoint("BOTTOMRIGHT", -36, 6)
    barText:SetJustifyH("LEFT")
    local function Arrow(dir, point, text)
        local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        b:SetSize(26, 26)
        b:SetPoint(point, dir < 0 and 6 or -6, 0)
        b:SetText(text)
        b:SetScript("OnClick", function() Cycle(dir) end)
    end
    Arrow(-1, "LEFT", "<")
    Arrow(1, "RIGHT", ">")
    local f = CreateFrame("Frame", nil, frame)
    f:SetScript("OnUpdate", function() Try(Tick) end) -- child of the window: it stops when the window hides
    ApplyAll()
end

-- Build the bar when the game window opens the first time.
ns.Listen("WindowOpened", function()
    EnsureBar()
    lastFlaps, lastState = 0, nil
    if resultFrame then resultFrame:Hide() end
end)

------------------------------------------------------------------------ command
local function ArtCommand(arg)
    if not bar then
        if not Window.IsShown() then Window.Open({ title = "Practice (art prototype)", practice = true }) end
        EnsureBar()
    end
    local cmd, rest = (arg or ""):match("^(%S*)%s*(.-)$")
    local up = cmd:upper()
    if VARIANTS[up] then
        SetVariant(up)
    elseif LISTS[cmd] then
        if cmd == "bird" and BIRDS[choice.bird].kind == "journal" and journalIndex < #JournalMounts()[Faction()] then
            journalIndex = journalIndex + 1 -- step through all journal mounts first
        else
            journalIndex = 1
            choice[cmd] = choice[cmd] % #LISTS[cmd] + 1
        end
        if cmd == "bird" then custom.display = nil end
        P[APPLY[cmd]]()
        P.UpdateBar()
    elseif cmd == "id" and tonumber(rest) then
        custom.display = tonumber(rest)
        if choice.bird == 1 then choice.bird = 2 end
        P.ApplyBird()
    elseif cmd == "anim" and tonumber(rest) then
        custom.anim = tonumber(rest)
        P.ApplyBird()
    elseif cmd == "face" and tonumber(rest) then
        custom.face = tonumber(rest)
        P.ApplyBird()
    elseif cmd == "zoom" and tonumber(rest) then
        custom.zoom = tonumber(rest)
        P.ApplyBird()
    elseif cmd == "treeid" and tonumber(rest) then
        trees.custom = tonumber(rest)
        if not PIPES[choice.pipes].tree then choice.pipes = 1 end
        P.ApplyPipes()
    elseif cmd == "flip" then
        trees.flip = -trees.flip
        Say("trees: mirror %s", trees.flip < 0 and "on" or "off")
    elseif cmd == "treesize" and tonumber(rest) then
        trees.mul = tonumber(rest)
        Say("trees: size x%.2f", trees.mul)
    elseif cmd == "top" then
        trees.topDown = not trees.topDown
        Say("trees: upside-down trees at the top %s", trees.topDown and "on" or "off")
    elseif cmd == "posmode" then
        trees.div = not trees.div
        Say("trees: position divided by scale %s", trees.div and "on" or "off")
    elseif cmd == "boxes" then
        trees.boxes = not trees.boxes
        P.ApplyPipes()
    elseif cmd == "dead" then
        P.ShowResult(Window.Game())
    else
        local j = JournalMounts()
        Say("variant %s. Mount journal: %d gryphons, %d wind riders. Atlas check: classicon-mage %s, %s %s.",
            variant, #j.gryphon, #j.wyvern, tostring(AtlasExists("classicon-mage")),
            FLAG_ATLAS[1], tostring(AtlasExists(FLAG_ATLAS[1])))
        P.UpdateBar()
    end
end
ns.Command("art", ArtCommand, "PROTOTYPE D|A|B|C|bird|pipes|sky|strip|result|id <n>|anim <n>|face <deg>|zoom <n>|dead")
-- Own slash command too: the old FlappyFlightFeel prototype also takes /ff.
SLASH_FLAPPYFLIGHTART1 = "/ffart"
SlashCmdList.FLAPPYFLIGHTART = ArtCommand
