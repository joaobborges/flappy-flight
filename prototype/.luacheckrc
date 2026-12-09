-- luacheck configuration for the PROTOTYPE (same rules as Forever BiS).
std = "lua51"
max_line_length = false
codes = true
ignore = { "212/self" }
exclude_files = { "test/" }

globals = {
    "FlappyFlightFeelDB",
    "SLASH_FLAPPYFLIGHTFEEL1",
    "SlashCmdList",
}

read_globals = {
    "BackdropTemplateMixin",
    "CreateFrame",
    "DEFAULT_CHAT_FRAME",
    "GetCVar",
    "GetFramerate",
    "GetTime",
    "InCombatLockdown",
    "IsShiftKeyDown",
    "SetCVar",
    "UIParent",
    "strsplit",
    "strtrim",
}
