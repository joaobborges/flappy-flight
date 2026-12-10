-- Leaderboard side panel (phase 3). Layout: ticket #13 "Decide the leaderboard panel layout".
-- - A side panel attached to the right edge of the game window, open by default.
--   The close button hides it, and the add-on remembers this choice.
-- - /ff board opens the panel alone, at the same place.
-- - Route list: your last route first, then all routes with records, sorted by name.
-- - Top 10 rows. If you are not in the top 10, one more row below a line shows your rank.
-- - Offline members: grey name. Equal scores: the earlier time is first, same rank.

local _, ns = ...
local Scores = ns.Scores

local Board = {}
ns.Board = Board

local PW, PH = 250, 360
local ROWS = 10
local ROW_H = 16
local LIST_ROWS = 5

local frame, titleText, routeText, statusText, ownLine, listTitle
local rows, ownRow, listButtons = {}, nil, {}
local selected
local listOffset = 0
local alone = false -- true: opened with /ff board, not with the game window

local function Settings() return ns.db.settings end

------------------------------------------------------------------------ helpers
local function ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "ffffffff" end
    return ("ff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
end

local function NameText(row)
    local color = row.online and ClassColor(row.class) or "ff808080"
    local text = ("|c%s%s|r"):format(color, row.name)
    if row.me and row.notShared then text = text .. " |cff808080(not shared)|r" end
    return text
end

local function SetRow(r, row)
    if not row then
        r.rank:SetText("")
        r.name:SetText("")
        r.score:SetText("")
        return
    end
    r.rank:SetText((row.me and "|cffffd100" or "") .. row.rank .. ".")
    r.name:SetText(NameText(row))
    r.score:SetText(row.score)
end

------------------------------------------------------------------------ refresh
function Board.Refresh()
    if not frame or not frame:IsShown() then return end
    local routes = Scores.Routes()
    if not selected or not Scores.ValidRoute(selected) then selected = routes[1] end

    -- Leaderboard of the selected route.
    local list = selected and Scores.Rows(selected) or {}
    routeText:SetText(selected and Scores.RouteName(selected) or "")
    local myIndex
    for i, row in ipairs(list) do
        if row.me then myIndex = i end
    end
    for i = 1, ROWS do SetRow(rows[i], list[i]) end
    if myIndex and myIndex > ROWS then
        SetRow(ownRow, list[myIndex])
        ownLine:Show()
    else
        SetRow(ownRow, nil)
        ownLine:Hide()
    end
    if not selected then
        statusText:SetText("No routes yet. Take a flight to play.")
    elseif #list == 0 then
        statusText:SetText("No scores yet. Be the first.")
    else
        statusText:SetText("")
    end
    titleText:SetText(Scores.GuildKey() and "Guild leaderboard" or "Your scores (no guild)")

    -- Route list with a mouse-wheel scroll.
    local maxOffset = math.max(0, #routes - LIST_ROWS)
    if listOffset > maxOffset then listOffset = maxOffset end
    for i = 1, LIST_ROWS do
        local b, route = listButtons[i], routes[i + listOffset]
        b.route = route
        if route then
            local mark = route == selected and "|cffffd100> |r" or "  "
            b.text:SetText(mark .. Scores.RouteName(route))
            b:Show()
        else
            b:Hide()
        end
    end
    listTitle:SetText(#routes > LIST_ROWS
        and ("Routes (%d-%d of %d)"):format(listOffset + 1, listOffset + LIST_ROWS, #routes)
        or "Routes")
end

------------------------------------------------------------------------ build
local function MakeRow(parent, y)
    local r = {}
    r.rank = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.rank:SetPoint("TOPLEFT", 12, y)
    r.rank:SetWidth(28)
    r.rank:SetJustifyH("RIGHT")
    r.name = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("TOPLEFT", 46, y)
    r.name:SetWidth(PW - 110)
    r.name:SetJustifyH("LEFT")
    r.score = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.score:SetPoint("TOPRIGHT", -14, y)
    r.score:SetJustifyH("RIGHT")
    return r
end

local function Build()
    frame = CreateFrame("Frame", "FlappyFlightBoard", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(PW, PH)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
    end
    tinsert(UISpecialFrames, "FlappyFlightBoard")

    titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", 14, -10)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() Board.Close(true) end)

    routeText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    routeText:SetPoint("TOPLEFT", 14, -32)
    routeText:SetWidth(PW - 28)
    routeText:SetJustifyH("LEFT")

    local y = -52
    for i = 1, ROWS do
        rows[i] = MakeRow(frame, y)
        y = y - ROW_H
    end
    ownLine = frame:CreateTexture(nil, "ARTWORK")
    ownLine:SetColorTexture(1, 1, 1, 0.25)
    ownLine:SetSize(PW - 28, 1)
    ownLine:SetPoint("TOPLEFT", 14, y - 3)
    ownRow = MakeRow(frame, y - 7)

    statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("TOPLEFT", 14, -54)
    statusText:SetWidth(PW - 28)

    listTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    -- Rows end at y = -212, the own row at -235. The route list is below it.
    listTitle:SetPoint("TOPLEFT", 14, -244)
    local listTop = -260
    for i = 1, LIST_ROWS do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(PW - 28, ROW_H)
        b:SetPoint("TOPLEFT", 14, listTop - (i - 1) * ROW_H)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH("LEFT")
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.1)
        b:SetScript("OnClick", function(self)
            if self.route then
                selected = self.route
                Board.Refresh()
            end
        end)
        listButtons[i] = b
    end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        listOffset = math.max(0, listOffset - delta)
        Board.Refresh()
    end)
    frame:SetScript("OnShow", function()
        Scores.RequestRoster()
        Board.Refresh()
    end)
    frame:Hide()
end

-- Attach the panel to the right edge of the game window (also when the window is hidden).
local function Place()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", ns.Window.Ensure(), "TOPRIGHT", -4, 0)
end

------------------------------------------------------------------------ API
-- Open the panel. route: the route to show (nil: the last route).
function Board.Open(route, isAlone)
    if not frame then Build() end
    alone = isAlone and true or false
    selected = route or ns.Window.Route() or selected or ns.db.lastRoute
    listOffset = 0
    Place()
    if frame:IsShown() then Board.Refresh() else frame:Show() end
end

-- Close the panel. byPlayer: the player clicked the close button.
function Board.Close(byPlayer)
    if not frame then return end
    if byPlayer and ns.Window.IsShown() then
        Settings().board = false -- remember: the game opens without the panel
        ns.Window.SetBoardButton(true)
    end
    frame:Hide()
end

function Board.IsShown() return frame ~= nil and frame:IsShown() end
function Board.Selected() return selected end
function Board.Frame() return frame end
function Board.Select(route)
    selected = route
    Board.Refresh()
end
function Board.Scroll(delta)
    listOffset = math.max(0, listOffset - delta)
    Board.Refresh()
end

------------------------------------------------------------------------ events
ns.Listen("WindowOpened", function(opts)
    if Settings().board then
        Board.Open(opts and opts.route, false)
        ns.Window.SetBoardButton(false)
    else
        ns.Window.SetBoardButton(true)
    end
end)

ns.Listen("WindowHidden", function()
    if not alone then Board.Close(false) end
end)

ns.Listen("BoardToggled", function()
    Settings().board = true
    Board.Open(ns.Window.Route(), false)
    ns.Window.SetBoardButton(false)
end)

ns.Listen("ScoresChanged", Board.Refresh)
ns.Listen("LimitChanged", Board.Refresh)

local function BoardCommand()
    if Board.IsShown() then
        Board.Close(false)
    else
        Board.Open(nil, not ns.Window.IsShown())
    end
end
ns.Command("board", BoardCommand, "show or hide the guild leaderboard")
ns.Command("top", BoardCommand, nil) -- plan 5.9 name for the same command
