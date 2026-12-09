-- Flappy Flight spike (phase 0). Test code only: it is not part of the add-on.
-- It logs the flight-path signals, the route key, a Space key test and guild
-- message tests. All lines go to the chat frame and to FlappyFlightSpikeDB.log.

local ADDON = ...
local PREFIX = "FFSpike"
local START_TIMEOUT = 10 -- seconds from TakeTaxiNode to the flight start
local MAX_LOG = 3000

local db
local hook        -- data saved when TakeTaxiNode fires
local flight      -- data for the flight in progress
local onTaxi = false
local autoSend = true
local lastAutoSend = 0

------------------------------------------------------------------------
-- Log
------------------------------------------------------------------------
local function Log(fmt, ...)
  local msg = select("#", ...) > 0 and fmt:format(...) or fmt
  local now = GetTime()
  local rel = hook and (" +%.2fs"):format(now - hook.t) or ""
  local line = ("[%s%s] %s"):format(date("%H:%M:%S"), rel, msg)
  print("|cff33ccffFFS|r " .. line)
  if db then
    table.insert(db.log, date("%Y-%m-%d ") .. line)
    if #db.log > MAX_LOG then table.remove(db.log, 1) end
  end
end

local resultNames = {}
if Enum and Enum.SendAddonMessageResult then
  for k, v in pairs(Enum.SendAddonMessageResult) do resultNames[v] = k end
end
local function ResultName(r)
  if type(r) == "number" then return ("%d(%s)"):format(r, resultNames[r] or "?") end
  return tostring(r)
end

------------------------------------------------------------------------
-- Taxi nodes and route key
------------------------------------------------------------------------
local function TaxiMapID()
  local id
  if GetTaxiMapID then id = GetTaxiMapID() end
  if (not id or id == 0) and FlightMapFrame and FlightMapFrame.GetMapID then
    id = FlightMapFrame:GetMapID()
  end
  if (not id or id == 0) and C_Map and C_Map.GetBestMapForUnit then
    id = C_Map.GetBestMapForUnit("player")
  end
  return id
end

-- Returns a table: slotIndex -> { nodeID, name, state }
local function NodesBySlot()
  local out, mapID = {}, TaxiMapID()
  if mapID and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
    if ok and nodes then
      for _, n in ipairs(nodes) do
        if n.slotIndex then out[n.slotIndex] = { nodeID = n.nodeID, name = n.name, state = n.state } end
      end
    end
  end
  return out, mapID
end

local function CurrentSlot()
  for i = 1, NumTaxiNodes() do
    if TaxiNodeGetType(i) == "CURRENT" then return i end
  end
end

------------------------------------------------------------------------
-- Space key test frame (shown during a flight)
------------------------------------------------------------------------
local keyFrame = CreateFrame("Frame", "FlappyFlightSpikeKeyFrame", UIParent, "BackdropTemplate")
keyFrame:SetSize(220, 60)
keyFrame:SetPoint("CENTER", 0, 200)
keyFrame:SetFrameStrata("DIALOG")
if keyFrame.SetBackdrop then
  keyFrame:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
end
keyFrame.text = keyFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
keyFrame.text:SetPoint("CENTER")
keyFrame.text:SetText("Spike: press SPACE\n(space count: 0)")
keyFrame.spaces = 0
keyFrame:Hide()
keyFrame:SetScript("OnKeyDown", function(self, key)
  if InCombatLockdown() then return end
  if key == "SPACE" then
    self:SetPropagateKeyboardInput(false)
    self.spaces = self.spaces + 1
    self.text:SetText(("Spike: press SPACE\n(space count: %d)"):format(self.spaces))
    Log("SPACE captured by the window (count %d). Did the character jump? Note it.", self.spaces)
  else
    self:SetPropagateKeyboardInput(true)
  end
end)

local function ShowKeyFrame(show)
  if InCombatLockdown() then Log("In combat: key frame not changed"); return end
  if show then
    keyFrame.spaces = 0
    keyFrame:EnableKeyboard(true)
    keyFrame:SetPropagateKeyboardInput(true)
    keyFrame:Show()
  else
    keyFrame:EnableKeyboard(false)
    keyFrame:Hide()
  end
end

------------------------------------------------------------------------
-- Flight state
------------------------------------------------------------------------
local function StartFlight(signal)
  if flight then return end
  flight = { t = GetTime(), signal = signal }
  local key = hook and hook.routeKey or "unknown"
  Log("FLIGHT START by %s. Route key %s (%s > %s)", signal, key,
    hook and hook.srcName or "?", hook and hook.dstName or "?")
  ShowKeyFrame(true)
end

local function EndFlight(signal)
  if not flight then return end
  local secs = GetTime() - flight.t
  local key = hook and hook.routeKey or "unknown"
  Log("FLIGHT END by %s. Route %s. Flight time %.1f s", signal, key, secs)
  if db and key ~= "unknown" then
    db.flightTimes[key] = db.flightTimes[key] or {}
    table.insert(db.flightTimes[key], math.floor(secs + 0.5))
  end
  ShowKeyFrame(false)
  flight, hook = nil, nil
end

hooksecurefunc("TakeTaxiNode", function(slot)
  local nodes, mapID = NodesBySlot()
  local src = CurrentSlot()
  local s, d = src and nodes[src], nodes[slot]
  hook = {
    t = GetTime(), dstSlot = slot, srcSlot = src, mapID = mapID,
    srcID = s and s.nodeID, dstID = d and d.nodeID,
    srcName = src and TaxiNodeName(src) or "?", dstName = TaxiNodeName(slot) or "?",
  }
  hook.routeKey = ("%s-%s"):format(tostring(hook.srcID), tostring(hook.dstID))
  Log("TakeTaxiNode fired. slot %s -> %s, nodeID %s -> %s, uiMapID %s, route key %s",
    tostring(src), tostring(slot), tostring(hook.srcID), tostring(hook.dstID),
    tostring(mapID), hook.routeKey)
  local myHook = hook
  C_Timer.After(START_TIMEOUT, function()
    if hook == myHook and not flight then
      Log("NO FLIGHT in %d s after TakeTaxiNode (cancel or no money?)", START_TIMEOUT)
      hook = nil
    end
  end)
end)

C_Timer.NewTicker(0.5, function()
  local now = UnitOnTaxi("player") and true or false
  if now ~= onTaxi then
    onTaxi = now
    Log("UnitOnTaxi changed to %s", tostring(now))
    if now then StartFlight("UnitOnTaxi poll") else EndFlight("UnitOnTaxi poll") end
  end
end)

------------------------------------------------------------------------
-- Guild message tests
------------------------------------------------------------------------
local function Send(text, channel)
  return C_ChatInfo.SendAddonMessage(PREFIX, text, channel or "GUILD")
end

local function BurstTest(n, channel)
  n = n or 15
  local counts = {}
  for i = 1, n do
    local r = Send(("burst %d/%d"):format(i, n), channel)
    local name = ResultName(r)
    counts[name] = (counts[name] or 0) + 1
    Log("burst %d on %s: result %s", i, channel or "GUILD", name)
  end
  local parts = {}
  for k, v in pairs(counts) do parts[#parts + 1] = k .. " x" .. v end
  Log("BURST %d on %s done: %s", n, channel or "GUILD", table.concat(parts, ", "))
end

local function SharedTest()
  if not IsInGroup() then Log("Shared test needs a party. Invite one player first."); return end
  BurstTest(10, "GUILD")
  BurstTest(5, "PARTY")
  Log("If PARTY gave throttle results, GUILD and PARTY share the allowance.")
end

local function CtlTest()
  local CTL = _G.ChatThrottleLib
  if not CTL then
    Log("ChatThrottleLib is not loaded. See the checklist: put it in Libs and add it to the TOC.")
    return
  end
  Log("ChatThrottleLib version %s. Sending 6 messages of 250 characters.", tostring(CTL.version))
  local t0 = GetTime()
  for i = 1, 6 do
    local body = ("ctl %d "):format(i) .. string.rep("x", 244)
    CTL:SendAddonMessage("NORMAL", PREFIX, body, "GUILD", nil, nil, function(_, didSend)
      Log("CTL message %d: didSend %s after %.2f s", i, tostring(didSend), GetTime() - t0)
    end, nil)
  end
end

local function AutoSend(reason)
  if not autoSend or not IsInGuild() then return end
  if GetTime() - lastAutoSend < 30 then return end
  lastAutoSend = GetTime()
  local inInstance, kind = IsInInstance()
  Log("AUTO send at %s (instance %s %s): result %s", reason, tostring(inInstance),
    tostring(kind), ResultName(Send("auto " .. reason)))
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:RegisterEvent("TAXIMAP_CLOSED")
ev:RegisterEvent("PLAYER_CONTROL_LOST")
ev:RegisterEvent("PLAYER_CONTROL_GAINED")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("ENCOUNTER_START")
ev:RegisterEvent("ENCOUNTER_END")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("ADDON_ACTION_BLOCKED")
ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")

ev:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    FlappyFlightSpikeDB = FlappyFlightSpikeDB or {}
    db = FlappyFlightSpikeDB
    db.log = db.log or {}
    db.flightTimes = db.flightTimes or {}
    local ok = C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    Log("Loaded. Prefix %s registered: %s", PREFIX, tostring(ok))
  elseif event == "PLAYER_LOGIN" then
    onTaxi = UnitOnTaxi("player") and true or false
    Log("Login. On taxi: %s. Type /ffs for help.", tostring(onTaxi))
  elseif event == "TAXIMAP_OPENED" then
    local nodes, mapID = NodesBySlot()
    local cur = CurrentSlot()
    local c = cur and nodes[cur]
    Log("TAXIMAP_OPENED. uiMapID %s, %d nodes, current slot %s nodeID %s (%s)",
      tostring(mapID), NumTaxiNodes(), tostring(cur), tostring(c and c.nodeID),
      cur and TaxiNodeName(cur) or "?")
  elseif event == "TAXIMAP_CLOSED" then
    Log("TAXIMAP_CLOSED")
  elseif event == "PLAYER_CONTROL_LOST" then
    Log("PLAYER_CONTROL_LOST. UnitOnTaxi now %s", tostring(UnitOnTaxi("player")))
    if hook and GetTime() - hook.t <= START_TIMEOUT then StartFlight("PLAYER_CONTROL_LOST") end
  elseif event == "PLAYER_CONTROL_GAINED" then
    local now = UnitOnTaxi("player")
    Log("PLAYER_CONTROL_GAINED. UnitOnTaxi now %s", tostring(now))
    if flight and not now then EndFlight("PLAYER_CONTROL_GAINED") end
  elseif event == "CHAT_MSG_ADDON" then
    local prefix, text, channel, sender = ...
    if prefix ~= PREFIX then return end
    if sender and UnitName("player") and sender:find(UnitName("player"), 1, true) == 1 then return end
    Log("RECEIVED from %s on %s, %d chars: %s", tostring(sender), tostring(channel),
      #(text or ""), (text or ""):sub(1, 20))
  elseif event == "ENCOUNTER_START" then
    local _, name = ...
    Log("ENCOUNTER_START %s", tostring(name))
    lastAutoSend = 0
    AutoSend("encounter")
  elseif event == "ENCOUNTER_END" then
    Log("ENCOUNTER_END")
  elseif event == "PLAYER_REGEN_DISABLED" then
    AutoSend("combat")
  else -- ADDON_ACTION_BLOCKED / FORBIDDEN
    local who, func = ...
    if who == ADDON then Log("%s: %s", event, tostring(func)) end
  end
end)

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_FLAPPYFLIGHTSPIKE1 = "/ffs"
SlashCmdList.FLAPPYFLIGHTSPIKE = function(msg)
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "burst" then BurstTest(tonumber(arg) or 15, "GUILD")
  elseif cmd == "shared" then SharedTest()
  elseif cmd == "ctl" then CtlTest()
  elseif cmd == "auto" then autoSend = not autoSend; Log("Auto send in combat and encounters: %s", tostring(autoSend))
  elseif cmd == "key" then ShowKeyFrame(not keyFrame:IsShown())
  elseif cmd == "nodes" then
    local nodes, mapID = NodesBySlot()
    Log("uiMapID %s, %d nodes", tostring(mapID), NumTaxiNodes())
    for i = 1, NumTaxiNodes() do
      local n = nodes[i]
      Log("slot %d: %s, type %s, nodeID %s", i, TaxiNodeName(i), TaxiNodeGetType(i), tostring(n and n.nodeID))
    end
  elseif cmd == "times" then
    for k, v in pairs(db.flightTimes) do Log("route %s: %s s", k, table.concat(v, ", ")) end
  elseif cmd == "log" then
    local n = tonumber(arg) or 20
    for i = math.max(1, #db.log - n + 1), #db.log do print(db.log[i]) end
  elseif cmd == "clear" then wipe(db.log); Log("Log cleared")
  else
    print("|cff33ccffFFS|r commands: /ffs nodes (at the flight master), /ffs key, /ffs times, " ..
      "/ffs burst [n], /ffs shared, /ffs ctl, /ffs auto, /ffs log [n], /ffs clear")
  end
end
