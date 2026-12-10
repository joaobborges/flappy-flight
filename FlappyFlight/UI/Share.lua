-- "Share scores" setting and the other settings commands (plan 5.9, ticket #12).
-- At the first login a Yes/No window asks the player. Until the answer, nothing is sent.

local _, ns = ...

local Share = {}
ns.Share = Share

local ASK_DELAY = 5 -- seconds after login: let the loading screen go first

function Share.Set(on)
    local s = ns.db.settings
    local was = s.share == true
    s.share = on and true or false
    if (s.share == true) ~= was then ns.Fire("ShareChanged", s.share, was) end
    ns.Print("Share scores with your guild: %s", s.share and "on" or "off")
end

StaticPopupDialogs.FLAPPYFLIGHT_SHARE = {
    text = "Flappy Flight\n\nShare your scores with your guild?\n\n"
        .. "You see the guild scores also when you do not share. "
        .. "You can change this later with /ff share.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() Share.Set(true) end,
    OnCancel = function(_, _, reason)
        -- Only the No button is an answer. If the window closes for another reason,
        -- the add-on asks again at the next login.
        if reason == "clicked" then Share.Set(false) end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
    preferredIndex = 3,
}

local asked = false
ns.On("PLAYER_ENTERING_WORLD", function()
    if asked or ns.db.settings.share ~= nil then return end
    asked = true
    ns.After(ASK_DELAY, function()
        if ns.db.settings.share == nil then StaticPopup_Show("FLAPPYFLIGHT_SHARE") end
    end)
end)

------------------------------------------------------------------------ commands
local function Toggle(key, arg, label)
    local s = ns.db.settings
    if arg == "on" then s[key] = true
    elseif arg == "off" then s[key] = false
    else s[key] = not s[key] end
    ns.Print("%s: %s", label, s[key] and "on" or "off")
end

ns.Command("share", function(arg)
    local on
    if arg == "on" then on = true
    elseif arg == "off" then on = false
    else on = ns.db.settings.share ~= true end
    Share.Set(on)
end, "on|off - share your scores with your guild")

ns.Command("alerts", function(arg)
    Toggle("alerts", arg, "Record alerts")
end, "on|off - a chat line when a guild member beats your best")

ns.Command("auto", function(arg)
    Toggle("autoOpen", arg, "Open the game at takeoff")
end, "on|off - open the game window at takeoff")

ns.Command("resetscores", function(arg)
    if arg ~= "yes" then
        ns.Print("This deletes all your scores on this character. Type /ff resetscores yes.")
        return
    end
    if ns.db.settings.share == true then ns.Sync.SendRemove() end
    ns.Scores.ResetMine()
    ns.Print("Your scores on this character are deleted.")
end, "yes - delete all your scores on this character")
