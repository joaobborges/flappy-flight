-- luacheck configuration for Updraft (same rules as Forever BiS).
std = "lua51"
max_line_length = false
codes = true
exclude_files = { "tools/", "spike/", "prototype/", ".release/" }
ignore = {
    "212/self", -- unused argument self
}

-- Globals that the add-on writes.
globals = {
    "UpdraftDB",
    "UpdraftCharDB",
    "StaticPopupDialogs",
    "SLASH_UPDRAFT1",
    "SLASH_UPDRAFT2",
    "SlashCmdList",
    "UISpecialFrames",
}

-- WoW API globals that the add-on reads. Add new names here when you use them.
read_globals = {
    "BackdropTemplateMixin",
    "C_AddOns",
    "C_ChatInfo",
    "C_GuildInfo",
    "C_Map",
    "C_TaxiMap",
    "C_Timer",
    "ChatThrottleLib",
    "CreateFrame",
    "debugprofilestop",
    "FlightMapFrame",
    "GetCVar",
    "GetFramerate",
    "GetGuildInfo",
    "GetGuildRosterInfo",
    "GetNormalizedRealmName",
    "GetNumGuildMembers",
    "GetTaxiMapID",
    "GetTime",
    "GuildRoster",
    "hooksecurefunc",
    "InCombatLockdown",
    "IsInGuild",
    "IsShiftKeyDown",
    "NO",
    "RAID_CLASS_COLORS",
    "SetCVar",
    "StaticPopup_Show",
    "strtrim",
    "TakeTaxiNode",
    "UnitFactionGroup",
    "TaxiNodeGetType",
    "time",
    "tinsert",
    "UIParent",
    "UnitClass",
    "UnitFullName",
    "UnitOnTaxi",
    "YES",
}
