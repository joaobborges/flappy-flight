# ChatThrottleLib on WoW: Forever

Ticket: [#5 Find how to embed ChatThrottleLib on Forever](https://github.com/joaobborges/flappy-flight/issues/5)
Date: 2026-12-09
Related plan sections: `docs/plan.md` 3.2 (Throttle), 4.2 (Code base), 5.3 (`Libs/ChatThrottleLib`), 5.8 (Sync protocol).

## Answer in short

- **Use the SVN trunk, not the last tagged release.** The trunk file has `CTL_VERSION = 32`. The newest build is `r94-alpha` (2026-08-05). The newest tagged release is `v29` (2024-05-07). v29 is too old for a 12.x-based client.
- **Official source:** WowAce SVN `https://repos.wowace.com/wow/chatthrottlelib/trunk`. The project pages are on WowAce and CurseForge.
- **Forever:** the code has no game-type or interface check. The 12.x fixes (r91 to r94) cover the APIs that Forever uses. Nobody has tested it in the game on Forever yet (see "Not confirmed").
- **Embed:** put `ChatThrottleLib.lua` in `Libs/ChatThrottleLib/`, load that file from our TOC, and fetch it with a `.pkgmeta` external with no `tag`.
- **License:** Public Domain. We can ship it in an MIT add-on.

## 1. Which version is current

| Fact | Source |
|---|---|
| The newest file on WowAce is `r94-alpha`, uploaded 2026-08-05, for Retail 11.2.5, 11.2.7 and 12.0.0. | https://www.wowace.com/projects/chatthrottlelib/files/8580643 |
| The newest file that is not an alpha is `v29`, uploaded 2024-05-07, for Retail 10.2.7 only. | https://www.wowace.com/projects/chatthrottlelib/files/5325041 , https://www.wowace.com/projects/chatthrottlelib/files |
| CurseForge shows v29 as the latest file. It shows the project's last update as 2026-08-05. | https://www.curseforge.com/wow/addons/chatthrottlelib |
| The trunk `ChatThrottleLib.lua` declares `local CTL_VERSION = 32`. | https://repos.wowace.com/wow/chatthrottlelib/trunk/ChatThrottleLib.lua |
| Changes after v29: r91 (2025-10-02) uses the correct namespace for `SendChatMessage`. r92 (2025-10-03) uses `C_BattleNet` when it is available. r93 (2025-11-18) lets the TOC load on 12.0. r94 (2026-08-05) ignores secret values in the hooks, because they can occur in combat with normal chat. | https://www.wowace.com/projects/chatthrottlelib/files/8580643 |
| Owner: `Forge_User_96189362`. Author: `nevcairiel`. The file header says "ChatThrottleLib by Mikk". | https://www.wowace.com/projects/13662 , https://repos.wowace.com/wow/chatthrottlelib/trunk/ChatThrottleLib.lua |

Why v29 is not enough: v29 is older than the 11.2.0 deprecation of the global `SendChatMessage` and older than the 12.0 secret values. Forever has the Midnight "disarmament" changes, including secrets ([Patch 1.60.1 notes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes)). The global `SendChatMessage` was deprecated in 11.2.0 ([API:SendChatMessage](https://warcraft.wiki.gg/wiki/API:SendChatMessage)). `C_ChatInfo.SendChatMessage` exists on Forever since 1.60.1 ([API C_ChatInfo.SendChatMessage](https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendChatMessage)). The r91 to r94 changes are exactly these fixes.

## 2. Official source

| Item | Value | Source |
|---|---|---|
| Repository type | Subversion | https://www.wowace.com/projects/chatthrottlelib/source |
| Checkout | `svn checkout https://repos.wowace.com/wow/chatthrottlelib/trunk chatthrottlelib` | https://www.wowace.com/projects/chatthrottlelib/source |
| Project page (WowAce) | https://www.wowace.com/projects/chatthrottlelib | https://www.wowace.com/projects/13662 |
| Project page (CurseForge) | https://www.curseforge.com/wow/addons/chatthrottlelib | same |

I found no official Git mirror. Ace3 also ships a copy inside `AceComm-3.0`, but that is a copy, not the source. I could not read the Ace3 GitHub repository from this session, so I did not compare that copy.

## 3. Does it work on Forever (interface 16001)

What the code shows (all from https://repos.wowace.com/wow/chatthrottlelib/trunk/ChatThrottleLib.lua):

- No check of `WOW_PROJECT_ID` or of the interface number. Only the library version is checked: a loaded copy with an equal or higher `CTL_VERSION` wins.
- Sends go through `C_ChatInfo.SendAddonMessage`, `C_ChatInfo.SendChatMessage` (fallback: global `SendChatMessage`) and `C_BattleNet.SendGameData` (fallback: `BNSendGameData`).
- Hooks use `hooksecurefunc`. They observe the calls and do not replace them. The hooks start with `if issecretvalue and (issecretvalue(text) or issecretvalue(destination)) then return end`.
- Result codes come from `Enum.SendAddonMessageResult`, with a local fallback table. Only `AddonMessageThrottle` (3) puts the queue on hold for a retry. `ChannelThrottle` is in the table but is not checked.
- Defaults: `MAX_CPS = 800`, `BURST = 4000`, `MIN_FPS = 20`.

What the client does (relevant facts):

| Fact | Source |
|---|---|
| Forever shares the Mainline UI architecture and most APIs of 12.1.5. The secrets changes from Midnight are active in Forever. | https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes |
| Forever interface is `16001`. TOC suffix `_Forever.toc` (alias of `_Camelot.toc`). Game type `camelot`, Mainline family. | https://warcraft.wiki.gg/wiki/TOC_format |
| Throttle: each prefix has 10 messages, and gets back 1 message each second. The server can change these values. The wiki says to use ChatThrottleLib or AceComm. | https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage |
| 12.0.0 added the results `AddOnMessageLockdown` (11) and `TargetOffline`. | https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage |
| Trial accounts on Forever cannot send add-on messages. | https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes |

Conclusion: the trunk (v32) is written for the same API that Forever uses. I expect it to work. It is not proven in the game.

Important for `docs/plan.md` 5.8:

1. **The server limit per prefix is lower than the CTL bandwidth limit.** The server allows 10 messages and then 1 message each second for each prefix. CTL holds a queue only when the send returns `AddonMessageThrottle`. A batch of 50 routes fits in fewer than 10 messages, so it is fine. Larger batches must use priority `"BULK"`.
2. **Use the callback to see failures.** `ChatThrottleLib:SendAddonMessage(prio, prefix, text, chattype, target, queueName, callbackFn, callbackArg)` returns nothing. The callback gets `(callbackArg, didSend, sendResult)`. Log `sendResult` in debug mode.
3. **`AddOnMessageLockdown` is not handled by CTL.** If the client blocks add-on messages (for example in an encounter), CTL drops the message and does not retry. Sync must accept a lost message (the login batch sends again next session).

## 4. How to embed

### 4.1 Folder

```
FlappyFlight/
  FlappyFlight.toc
  Libs/
    ChatThrottleLib/
      ChatThrottleLib.lua
```

The header of `ChatThrottleLib.lua` says: "Just copy this file into your addon directory, add it to the .toc, and it's done." There is no `.xml` file to load. (Source: https://repos.wowace.com/wow/chatthrottlelib/trunk/ChatThrottleLib.lua)

The external also brings `ChatThrottleLib.toc`. That file is used only when CTL runs as a standalone add-on. Our TOC does not load it. Its `## Interface` lists 110205, 110207 and 120000, not 16001, so do not use it as a standalone add-on on Forever.

### 4.2 TOC line

Load it before our own files:

```
## Interface: 16001
## Title: Flappy Flight
## SavedVariables: FlappyFlightDB

Libs\ChatThrottleLib\ChatThrottleLib.lua

Core.lua
...
```

The library sets the global `_G.ChatThrottleLib`. Use it as `ChatThrottleLib:SendAddonMessage("NORMAL", "FlappyFlight", msg, "GUILD")`. Priorities: `"BULK"`, `"NORMAL"`, `"ALERT"`. (Source: same Lua file.)

Suggestion: `"ALERT"` for a new record (`R`), `"BULK"` for the login batch (`B`), `"NORMAL"` for hello (`H`).

### 4.3 .pkgmeta external

```yaml
package-as: FlappyFlight

externals:
  Libs/ChatThrottleLib:
    url: https://repos.wowace.com/wow/chatthrottlelib/trunk
    type: svn
```

- The BigWigs packager supports SVN externals. For SVN only `tag` is supported. The packager guesses the type from the URL; `type: svn` makes it explicit. Source: https://github.com/BigWigsMods/packager/wiki/Preparing-the-PackageMeta-File
- **Do not set `tag: latest`.** For SVN, `latest` takes the newest tag. The newest tag I could see is `v29`, which does not have the 12.x fixes. Without a tag, the packager takes the trunk head.
- Add `Libs/` to `.gitignore` if you only use the packager. Or commit a copy of the file for `/reload` tests without the packager. Pick one. A committed copy is easier for local tests because the client loads from the folder as it is.

## 5. License

| Fact | Source |
|---|---|
| "LICENSE: ChatThrottleLib is released into the Public Domain" (file header). | https://repos.wowace.com/wow/chatthrottlelib/trunk/ChatThrottleLib.lua |
| WowAce and CurseForge show the license as "Public Domain". | https://www.wowace.com/projects/13662 , https://www.curseforge.com/wow/addons/chatthrottlelib |

Compatible with MIT: yes. Public Domain code has no conditions, so we can ship it inside an MIT add-on. Our MIT license covers only our own files. Do not put our MIT header on `ChatThrottleLib.lua`.

Small note (not legal advice): some countries do not accept a public domain dedication, and the file has no fallback license (like CC0 or the Unlicense). For a guild add-on this risk is very low. Add one line to the README: "Includes ChatThrottleLib by Mikk (Public Domain)."

## 6. Not confirmed

1. **In-game test on Forever.** No source says that CTL v32 runs on Forever. Test in phase 0 or 3: load it, send on `GUILD`, check for Lua errors and `sendResult`.
2. **That `CTL_VERSION = 32` is exactly r94.** The trunk file says 32. The r94 changelog does not give the version number.
3. **SVN tag list.** I could not open the SVN directory listing (robots.txt block and the session proxy). I did not see a tag newer than `v29`. If a newer tag exists, `tag: <that tag>` is better than trunk.
4. **Whether the global `SendChatMessage` still exists on Forever.** The wiki has no Forever row for it. CTL does not need it (it uses `C_ChatInfo.SendChatMessage` first).
5. **When `AddOnMessageLockdown` occurs on Forever** (combat, encounters, instances). The wiki lists the code but does not explain the rule.
6. **The Ace3 copy of CTL.** I could not read the Ace3 GitHub repository from this session to compare versions.
