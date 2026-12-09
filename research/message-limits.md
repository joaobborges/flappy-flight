# Guild add-on message limits on Forever

Ticket: [#6](https://github.com/joaobborges/flappy-flight/issues/6). Research date: 2026-12-09.
Related plan sections: `docs/plan.md` 3.2 (API facts), 5.8 (sync protocol), 7 (items 5 and 6).

## Short answer

1. **Server limit, per prefix:** 10 messages burst, then 1 message per second. The limit is for each registered prefix and applies to all chat types, `GUILD` included, since Retail 10.2.7. The server can change these numbers at any time. [1]
2. **ChatThrottleLib limit, all add-ons together:** 800 bytes per second, burst 4000 bytes, 40 bytes overhead for each message. It is much slower for 5 seconds after each loading screen. [3]
3. **A batch of 50 routes is 4 to 6 messages.** In normal play, all of them go in the same frame (less than 0.1 s). The worst realistic case is about 6 to 8 seconds (details in "Batch of 50 routes").
4. **Instance lockdown (12.0.0 and later on Retail):** add-ons cannot send messages, and chat comes to Lua as "secret values", while a Mythic keystone run, a PvP match, or an instance encounter is in progress. Combat in the open world is not on the list. [2] I could not confirm that Forever enforces this lockdown. The return code `AddOnMessageLockdown` (11) is in the API that Forever uses. [1]
5. **ChatThrottleLib retries only result 3 (`AddonMessageThrottle`).** Results 8 (`ChannelThrottle`), 10 (`NotInGuild`) and 11 (`AddOnMessageLockdown`) remove the message from the queue. The callback gets `didSend = false`. The message is lost if our code does not send it again. [4]

## Server limits for `C_ChatInfo.SendAddonMessage`

Source: Warcraft Wiki, [API C_ChatInfo.SendAddonMessage][1].

| Fact | Quote or value |
|---|---|
| Burst for each prefix | "Each registered prefix is given an allowance of 10 addon messages that can be sent." |
| Refill | "Each prefix regains its allowance at a rate of 1 message per second, up to the original maximum of 10 messages." |
| Whisper exception | "This restriction does not apply to whispers outside of instanced content." (Not relevant for `GUILD`.) |
| Values can change | "All numbers provided above are the default values, however these can be dynamically reconfigured by the server at any time." |
| When the allowance is empty | The call returns `Enum.SendAddonMessageResult.AddonMessageThrottle` (3). |
| Total rate | Too much data on many prefixes at the same time can disconnect the client. The wiki tells authors to use ChatThrottleLib or AceComm. |
| Result means "queued" | The return value says the message was queued, not that it was delivered. |
| History | 10.0.2: RAID throttle. 10.2.0: PARTY throttle. 10.2.7: all chat types get the per-prefix throttle, and the function returns a result code. 12.0.0: new results `AddOnMessageLockdown` (11) and `TargetOffline` (12). 11.1.0: `NotInGuild` (10). |
| Forever | The page lists Forever as a game type for this function. Forever 1.60.1: trial and veteran accounts cannot send add-on messages. |

Result codes (from [1]): 0 Success, 1 InvalidPrefix, 2 InvalidMessage, 3 AddonMessageThrottle, 4 InvalidChatType, 5 NotInGroup, 6 TargetRequired, 7 InvalidChannel, 8 ChannelThrottle, 9 GeneralError, 10 NotInGuild, 11 AddOnMessageLockdown, 12 TargetOffline.

Not documented:

- What `ChannelThrottle` (8) means, and what limit causes it.
- Whether the 10-message allowance is shared by all chat types for one prefix, or separate for each chat type. The wiki says "each registered prefix".
- A separate number for `GUILD`. No source gives one. The per-prefix numbers above are the only documented numbers.

## ChatThrottleLib (client side)

Source: ChatThrottleLib v32 in the Ace3 repository, commit `8767719` ([source][3]). AceComm-3.0 sends all its messages through this library ([AceComm source][5]).

| Setting | Value | Code comment |
|---|---|---|
| `MAX_CPS` | 800 bytes/s | "2000 seems to be safe if NOTHING ELSE is happening. let's call it 800." |
| `MSG_OVERHEAD` | 40 bytes | Added to the size of each message. |
| `BURST` | 4000 bytes | "WoW's server buffer seems to be about 32KB. 8KB should be safe, but seen disconnects on _some_ servers. Using 4KB now." |
| `MIN_FPS` | 20 | Below 20 FPS: output rate is cut by half and there is no burst. |
| After `PLAYER_ENTERING_WORLD` | `avail = 0`, then for 5 s the refill is 10 % (80 B/s), capped at 400 bytes. | "First 5 seconds after startup/zoning: VERY hard clamping" |
| Update tick | `OnUpdate` runs each 0.08 s. Blocked queues are tried again each 0.35 s. | |

Important behavior ([Despool and SendAddonMessageInternal][4]):

- Size counted for `SendAddonMessage` = `#text + 40`. A full 255-character message counts as 295 bytes.
- If the queue is empty and there is enough bandwidth, the message is sent at once, in the same call.
- If the server returns 3 (`AddonMessageThrottle`), the message stays in a "blocked" queue and is tried again after 0.35 s.
- Every other result (8, 10, 11, ...) is final: the message leaves the queue, and the callback gets `(callbackArg, didSend=false, sendResult)`.
- The bandwidth is shared with every other add-on that uses ChatThrottleLib (and AceComm). A busy guild add-on can slow our batch.

## Batch of 50 routes

Message format (plan 5.8): `B|1|` + entries `<routeKey>,<score>,<ts>;`. The header is 4 characters, so 251 characters are free for entries.

Assumptions: `routeKey` is `<srcNodeID>-<dstNodeID>` (plan 5.5). `ts` is a Unix time from `time()` (10 digits). `score` is 1 to 5 digits.

| Case | Example entry | Length | Entries per message | Messages for 50 routes |
|---|---|---|---|---|
| Short IDs | `6-7,123,1765300000;` | 19 | 13 | 4 |
| Long IDs | `2345-2346,99999,1765300000;` | 27 | 9 | 6 |

Time to send (calculated from [1] and [3], not measured):

| Situation | Limit that controls the time | Time for 6 messages |
|---|---|---|
| Normal: batch 15 to 45 s after login, allowance full, CTL bandwidth full | 6 messages < 10 burst; 6 x 295 = 1770 bytes < 4000 burst | Same frame, < 0.1 s |
| Prefix allowance empty (for example, 10 other `FlappyFlight` messages in the last seconds) | 1 message/s from the server; CTL retries each 0.35 s | About 6 s |
| A loading screen just before the batch | CTL hard clamp: 80 B/s for 5 s, then 800 B/s | About 6 to 7 s |
| FPS below 20 | CTL: 400 B/s refill, no burst | About 3 to 4 s |
| Instance lockdown (if Forever enforces it) | Server refuses with result 11; CTL drops the messages | Never, unless our code sends again later |

Conclusion: the plan in 5.8 is safe for the rate limits. Keep every `FlappyFlight` burst at 10 messages or fewer (hello + batch + records). With 50 routes, the batch uses 4 to 6 of the 10.

## Combat and instance restrictions

Source: Warcraft Wiki, [Patch 12.0.0/API changes/notes][2] (copy of Blizzard's Midnight alpha and beta posts).

- Alpha launch (October 1): in instances, "chat messages will be sent to Lua as Secret Values, and addons are not allowed to send communications to other players".
- Alpha 3 (October 11): first "restricted entirely while inside an instance", then changed to apply "only when any of the following are true": "A mythic keystone run has started and not yet completed.", "A PvP match has started and not yet completed.", "An instance encounter is in progress."
- Combat is not on that list. (The same notes add "The player is in combat" to other restrictions, for example cooldowns, but not to chat.)
- Beta 3 (December 1): the CVar `addonChatRestrictionsForced` "will force the client into the chat lockdown state". It does not persist after a client restart. This is useful for a test.
- Beta 4 (December 8): some chat events are "no longer secret in chat lockdown".

What this means for Flappy Flight:

- Flights are in the open world, so records sent after landing are not affected.
- The login batch can fail if the player logs in or reloads inside an instance during an encounter, a keystone run or a PvP match. Then the result is 11 and ChatThrottleLib drops the message.
- Receive: a guild member who is in lockdown may not get our message, or may get it as a secret value that Lua cannot read. The next batch fixes this, because every client sends a batch each session.

## Not confirmed

1. Forever enforces the 12.0.0 chat lockdown (result 11). No Forever-specific source says yes or no.
2. `CHAT_MSG_ADDON` behavior for the receiver during lockdown (event does not fire, or payload is secret). The [CHAT_MSG_ADDON page][6] has no notes about this.
3. The meaning of `ChannelThrottle` (8) for `GUILD`, and if there is a `GUILD` limit that is separate from the per-prefix limit.
4. Whether Forever uses the default values (10 burst, 1/s). The server can change them.
5. Whether the allowance is shared by all chat types for one prefix.
6. A client-side function to ask "am I in chat lockdown?". I found none in a primary source. Do not depend on one.

## Recommended in-game tests (replace plan section 7, items 5 and 6)

Use two accounts in one guild. Use a debug add-on that prints the result code of each send and counts `CHAT_MSG_ADDON` on the receiver.

1. **Raw burst:** call `C_ChatInfo.SendAddonMessage("FlappyFlight", <255 chars>, "GUILD")` 15 times in one frame. Expected: 10 results of 0, then results of 3. Then send 1 each 0.5 s and see the refill rate (expected 1/s). Count received messages on the second account.
2. **Shared allowance:** use 10 sends on `GUILD`, then 1 on `PARTY` with the same prefix. Result 3 means the allowance is shared.
3. **Batch with CTL:** send a 50-route batch (6 messages) through `ChatThrottleLib:SendAddonMessage("BULK", ...)` with a callback. Log `GetTime()`, `didSend`, `sendResult` for each message. Do it (a) in normal play, (b) right after a loading screen, (c) right after 10 raw sends.
4. **Lockdown:** in a dungeon, during a boss encounter, send one message. Check the result (11 or not). Do it again with `/console addonChatRestrictionsForced 1` in the open world if Forever has that CVar. On the receiver, stand in an encounter and check if `CHAT_MSG_ADDON` fires and if the text is readable.
5. **Open-world combat:** send while in combat with a mob. Expected: result 0 and the message arrives.

## Changes to suggest for the plan

- 5.8: use the ChatThrottleLib callback. If `sendResult` is 11 or 8, keep the batch and try again later (for example on `PLAYER_ENTERING_WORLD`, or after a timer). Do not trust `didSend` from the return value alone; it only means "queued".
- 5.8: send with priority `"BULK"` for the batch and `"NORMAL"` for records, so other add-ons are not slowed.
- 3.2: add the numbers in this file (10 burst, 1/s, CTL 800 B/s and 4000 B burst) with their sources.

## Sources

[1]: https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage
[2]: https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes
[3]: https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/ChatThrottleLib.lua#L54-L65
[4]: https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/ChatThrottleLib.lua#L312-L431
[5]: https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/AceComm-3.0.lua#L117-L136
[6]: https://warcraft.wiki.gg/wiki/CHAT_MSG_ADDON

1. Warcraft Wiki, API C_ChatInfo.SendAddonMessage: <https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage>
2. Warcraft Wiki, Patch 12.0.0/API changes/notes: <https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes>
3. ChatThrottleLib v32 settings: <https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/ChatThrottleLib.lua#L54-L65>
4. ChatThrottleLib `UpdateAvail`, result handling and `Despool`: <https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/ChatThrottleLib.lua#L312-L431>
5. AceComm-3.0 calls to ChatThrottleLib: <https://github.com/WoWUIDev/Ace3/blob/8767719942600158bd696f759391a6e0af8ad2b6/AceComm-3.0/AceComm-3.0.lua#L117-L136>
6. Warcraft Wiki, CHAT_MSG_ADDON: <https://warcraft.wiki.gg/wiki/CHAT_MSG_ADDON>
