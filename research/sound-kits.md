# Sound kits for the game on Forever

Ticket: [#20](https://github.com/joaobborges/flappy-flight/issues/20). Research date: 2026-12-10.
Related plan sections: `docs/plan.md` (settings `sound = true`, phase 4 "Polish": sound, "new record" moment).

## Short answer

1. **All suggested IDs are `SOUNDKIT` constants that exist in the Forever 1.60.1 UI source** (`Blizzard_SharedXML/Mainline/SoundKitConstants.lua`, branch `forever`, build 71346) [1]. The same names have the same IDs in the Classic Era 1.15.9 table [2], so they are old, stable kits. Use the names (`SOUNDKIT.READY_CHECK`), not the bare numbers, where a name exists.
2. **What I could not confirm:** that every kit is audible in the Forever client (that the sound files ship). The constant table is shared mainline code. Test each one in game with `/run PlaySound(ID)` before you pick it. I also could not look up creature kits (gryphon wing flaps): wago.tools and wow.tools were not reachable from this session, so there are **no gryphon / wing-flap IDs** in this note.
3. **How to play:** `PlaySound(SOUNDKIT.X, "SFX")`. `PlaySound` is `C_Sound.PlaySound` [3][4]. Channel `"SFX"` obeys the player's "Sound Effects" on/off and volume; `"Master"` ignores the SFX switch and obeys only the master switch [5]. Use `"SFX"`, and also obey our own `settings.sound` flag.
4. **Limits:** no documented rate limit for `PlaySound` or `PlaySoundFile` [5][6]. `forceNoDuplicates` stops the same kit from stacking. The "secret values" rule (`SecretArguments = "AllowedWhenUntainted"`) only matters if you pass a secret value; our IDs are plain numbers, so it does not affect us [3][7]. `PlaySoundFile` takes a FileDataID or a path to a `.ogg`/`.mp3` in our own add-on folder; the file must exist at login or `/reload` [6].

## Candidate kits

All IDs below are in the Forever constant table [1] and in the Classic Era (Vanilla) table [2] with the same value, unless the row says otherwise. "Used by Blizzard for" comes from a `grep` of the Forever UI source [1]. The sound character is a guess from the name and use; listen in game before you decide.

### Flap (plays very often, must be short and quiet)

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `IG_ABILITY_PAGE_TURN` | 836 | Spellbook page turn. Short, soft. |
| B | `U_CHAT_SCROLL_BUTTON` | 1115 | Chat scroll button click. Very short. |
| C | `IG_MAINMENU_OPTION_CHECKBOX_ON` | 856 | Options checkbox click. |
| D (custom) | add-on file via `PlaySoundFile("Interface\\AddOns\\FlappyFlight\\Media\\flap.ogg", "SFX")` | n/a | Only way to get a real wing flap without a DB2 lookup. Needs a licensed or self-made `.ogg`. [6] |

Not confirmed: creature kits for gryphon / wyvern / bat wing flaps. They exist in `SoundKitEntry.db2`, but I could not reach wago.tools or wow.tools to get IDs. Next step: search `SoundKitName` for `gryphon` on wago.tools, then test with `/run PlaySound(id)` on Forever.

### Pass a pipe (score +1)

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `LOOT_WINDOW_COIN_SOUND` | 120 | Coin loot clink. Classic "point" feel. |
| B | `IG_BACKPACK_COIN_OK` | 865 | Coin dialog OK. |
| C | `MAP_PING` | 3175 | Minimap ping. Blizzard uses it for map POI events. |

### Crash

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `PUT_DOWN_SMALL_CHAIN` | 1212 | Item put-down sound (metallic). |
| B | `INTERFACE_SOUND_LOST_TARGET_UNIT` | 684 | Lose-target sound. Short, "end" feel. |
| C | `IG_QUEST_CANCEL` | 879 | Quest dialog cancel. |

### Landing (flight ends, game closes)

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `IG_QUEST_LIST_COMPLETE` | 878 | Quest complete (turn-in). Very classic. Blizzard also uses it in a static popup. |
| B | `UI_BATTLEGROUND_COUNTDOWN_FINISHED` | 25478 | End of the start timer (`Timer.lua`). |
| C | `IG_MAINMENU_CLOSE` | 851 | Neutral "window closed". |

### New personal best

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `UI_CHALLENGES_NEW_RECORD` | 33338 | Challenge mode "new record". Name matches our case. |
| B | `UI_70_CHALLENGE_MODE_NEW_RECORD` | 74438 | Legion Mythic+ "new record". |
| C | `LFG_REWARDS` | 17316 | Dungeon finder reward fanfare (`AlertFrameSystems.lua`). |

Not confirmed: the classic level-up jingle. It is not in the `SOUNDKIT` table (Forever or Vanilla) [1][2]; the engine plays it. Community add-ons often use kit 888 for it; I could not verify 888 in DB2 from this session.

### Guild record alert (another guild member beat the guild record)

| Option | Constant | ID | Notes |
|---|---|---|---|
| A | `UI_BNET_TOAST` | 18019 | Battle.net friend toast. Soft, clearly "social". Also used by the Delves toast. |
| B | `TELL_MESSAGE` | 3081 | Whisper received (`ChatFrameOverrides.lua`). Players know it means "someone talks to you". Can confuse with real whispers. |
| C | `READY_CHECK` | 8960 | Ready check. Very loud and urgent; maybe too much for an add-on alert. `RAID_WARNING` (8959) has the same problem. |

## How to play a sound

Signature from Blizzard's generated API docs for Forever [3]:

```
success, soundHandle = C_Sound.PlaySound(soundKitID [, uiSoundSubType, forceNoDuplicates, runFinishCallback, overridePriority, volumeOverride])
-- global alias in Blizzard_SharedXML/Mainline/Sound.lua:  PlaySound = C_Sound.PlaySound
```

- `C_Sound.PlaySoundWithOptions({ soundKitID = ..., uiSoundSubType = ..., volumeOverride = ... })` also exists in Forever [3][8]. `volumeOverride` is marked 12.1.0 on the wiki [8].
- Channel (2nd argument). Wiki list [5]: `"Master"`, `"Music"`, `"SFX"` (default), `"Ambience"`, `"Dialog"`, `"Talking Head"`. Each has an enable CVar and a volume CVar, for example `"SFX"` uses `Sound_EnableSFX` and `Sound_SFXVolume`; `"Master"` uses `Sound_EnableAllSound` and `Sound_MasterVolume`.
- Forever source also uses new sub-type strings `"Gameplay SFX"` and `"Voice"` (Cooldown Viewer, combat audio alerts) and has a CVar `Sound_EnableGameplaySFX` [1]. Not documented on the wiki; I do not recommend them for us.
- **Respect the player:** use `"SFX"`. If the player turns off sound effects, `PlaySound` returns `nil` (no sound) [5]. Do not use `"Master"`: it plays even when the SFX switch is off. Also check our own `settings.sound`.
- `forceNoDuplicates`: the wiki says the default is `true` [5]; Blizzard's generated docs say `false` [3]. Pass it explicitly. For flap, `true` stops stacking of the same kit.
- `StopSound(soundHandle [, fadeoutMs])` stops a sound; Blizzard uses it for loops [1].
- `runFinishCallback = true` fires `SOUNDKIT_FINISHED` with the handle [3][5].

Example:

```lua
local SFX = {
  flap  = SOUNDKIT.IG_ABILITY_PAGE_TURN,      -- 836
  score = SOUNDKIT.LOOT_WINDOW_COIN_SOUND,    -- 120
  crash = SOUNDKIT.PUT_DOWN_SMALL_CHAIN,      -- 1212
  land  = SOUNDKIT.IG_QUEST_LIST_COMPLETE,    -- 878
  best  = SOUNDKIT.UI_CHALLENGES_NEW_RECORD,  -- 33338
  guild = SOUNDKIT.UI_BNET_TOAST,             -- 18019
}

local lastFlap = 0
function FF.PlaySfx(key)
  if not FlappyFlightDB.settings.sound then return end
  local id = SFX[key]; if not id then return end
  if key == "flap" then                       -- own throttle, ~12 per second max
    local now = GetTime(); if now - lastFlap < 0.08 then return end; lastFlap = now
  end
  PlaySound(id, "SFX", true)                  -- channel SFX: obeys the player's sound effects setting
end
```

## Limits and restrictions

| Topic | Finding | Source |
|---|---|---|
| Rate limit | None documented for `PlaySound` or `PlaySoundFile`. | [5][6] |
| Duplicates | `forceNoDuplicates` prevents the same kit playing twice at once. Default differs between wiki (true) and Blizzard docs (false). | [3][5] |
| Secret values (12.x / Forever) | `PlaySound` and `PlaySoundWithOptions` have `SecretArguments = "AllowedWhenUntainted"`: they accept a secret argument only from untainted (Blizzard) code. Add-on code is tainted, so do not pass secret values. Plain number IDs are not secret, so this does not affect us. | [3][7] |
| `MayReturnNothing` | `PlaySound` can return nothing. Do not depend on the return values. | [3] |
| Instance lockdown | No restriction for sounds found (the lockdown in the message-limits research is for add-on messages). | [3] |
| `PlaySoundFile` | FileDataID or add-on path only; game file paths removed in 8.2.0. Only `.ogg` and `.mp3`. File must exist at login or reload. | [6] |
| Forever support | The wiki lists `PlaySound` and `PlaySoundFile` for game type "forever" 1.60.1 (added 1.60.1). | [5][6] |
| Muted by player | Returns `nil` / no sound when the channel is muted. | [5] |

## Open items

- Test each candidate in game on Forever (`/run PlaySound(836, "SFX")` etc.) and pick one per event.
- Look up gryphon / wing-flap creature kits on wago.tools `SoundKitName` / `SoundKitEntry` (not reachable from this session).
- Check whether kit 888 (level-up) plays on Forever.

## Sources

1. Gethe/wow-ui-source, branch `forever`, commit `733304d` "1.60.1 (71346)": `Interface/AddOns/Blizzard_SharedXML/Mainline/SoundKitConstants.lua`, `Sound.lua`, and `grep` of `PlaySound(` uses. https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXML/Mainline/SoundKitConstants.lua
2. Gethe/wow-ui-source, branch `classic_era`, commit `7ad9be4` "1.15.9 (71313)": `Interface/AddOns/Blizzard_SharedXML/Vanilla/SoundKitConstants.lua`. https://github.com/Gethe/wow-ui-source/blob/classic_era/Interface/AddOns/Blizzard_SharedXML/Vanilla/SoundKitConstants.lua
3. Gethe/wow-ui-source, branch `forever`: `Interface/AddOns/Blizzard_APIDocumentationGenerated/SoundDocumentation.lua`. https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SoundDocumentation.lua
4. Gethe/wow-ui-source, branch `forever`: `Interface/AddOns/Blizzard_SharedXML/Mainline/Sound.lua`. https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXML/Mainline/Sound.lua
5. Warcraft Wiki, API PlaySound. https://warcraft.wiki.gg/wiki/API:PlaySound
6. Warcraft Wiki, API PlaySoundFile. https://warcraft.wiki.gg/wiki/API:PlaySoundFile
7. Warcraft Wiki, Secret aspects (SecretArguments). https://warcraft.wiki.gg/wiki/Secret_aspects
8. Warcraft Wiki, API C_Sound.PlaySoundWithOptions. https://warcraft.wiki.gg/wiki/API:C_Sound.PlaySoundWithOptions
