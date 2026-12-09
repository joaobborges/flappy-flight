-- luacheck configuration for Flappy Flight (same rules as Forever BiS).
std = "lua51"
max_line_length = false
codes = true
exclude_files = { "tools/", "spike/", "prototype/", ".release/" }
ignore = {
    "212/self", -- unused argument self
}

-- Globals that the add-on writes.
globals = {
    "FlappyFlightDB",
    "SLASH_FLAPPYFLIGHT1",
    "SlashCmdList",
    "UISpecialFrames",
}

-- WoW API globals that the add-on reads. Add new names here when you use them.
read_globals = {
    "BackdropTemplateMixin",
    "C_AddOns",
    "C_Map",
    "C_TaxiMap",
    "CreateFrame",
    "FlightMapFrame",
    "GetCVar",
    "GetFramerate",
    "GetTaxiMapID",
    "GetTime",
    "hooksecurefunc",
    "InCombatLockdown",
    "IsShiftKeyDown",
    "SetCVar",
    "strtrim",
    "TakeTaxiNode",
    "TaxiNodeGetType",
    "tinsert",
    "UIParent",
}
