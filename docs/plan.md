# Flappy Flight: add-on plan

Status: decisions made (3 question rounds with Joao). Date: 2026-12-09.
Working name: "Flappy Flight" (placeholder, change it when you want).

## 1. Summary

Flappy Flight is a World of Warcraft add-on. When you take a flight path, a small portrait window opens with a Flappy Bird style game. Each route (for example Ironforge to Menethil Harbor) has its own leaderboard. The leaderboard shows only guild members who use the add-on.

This document gives the research results, the recommended design, the build phases and the open decisions.

## 2. My assumptions (correct them if they are wrong)

| # | Assumption | Why |
|---|---|---|
| A1 | The target client is WoW: Forever (interface 16001). | Your other add-on is for Forever, and your example route is a classic route. |
| A2 | The game is a side-scroll game in a portrait window (the same as the original phone game). | You said "Tetris like window, but vertically". |
| A3 | A route has a direction. Ironforge to Menethil and Menethil to Ironforge are two leaderboards. | The flight time can be different, and it is simpler. |
| A4 | There is no external server. Sync uses in-game add-on messages on the guild channel. | An add-on cannot call the internet. |
| A5 | No libraries except ChatThrottleLib. | The messages are small. Fewer dependencies are easier to maintain. |

## 3. Research results

### 3.1 Similar add-ons (this idea is not new)

Many flight path minigame add-ons were released in 2026, most of them for Forever. I read only the CurseForge pages, not the code.

| Add-on | What it does | URL |
|---|---|---|
| SkyStack | Falling-block game on flight paths. Guild, party and raid leaderboard. Three flight detection triggers. | https://www.curseforge.com/wow/addons/skystack |
| PuzzleMaster | Match-3 game. Best score per route, compared with guild and group. Tells you when a person beats your route record. | https://www.curseforge.com/wow/addons/puzzlemaster |
| Brainrot Flyer | Three minigames (one is a gryphon run) on takeoff, with a leaderboard. | https://www.curseforge.com/wow/addons/brainrot-flyer |
| Darkmoon Arcade | Arcade pack. Includes "Flappy Griffin". | https://www.curseforge.com/wow/addons/darkmoon-arcade |
| Azeroth Arcade | Arcade pack. Includes "Flappy Wyvern". | https://www.curseforge.com/wow/addons/azeroth-arcade |
| Flight Games | Calm games for flight paths with a landing timer. | https://www.curseforge.com/wow/addons/flight-games |
| TetFlightGame | Falling-block game on flight paths. | https://www.curseforge.com/wow/addons/tetflightgame |
| Nokkan's Sky Courier | Cargo-drop game. The round is as long as the flight. | https://www.curseforge.com/wow/addons/nsc |

What this means:

- The technical risk is low. Other add-ons do flight detection, a game loop and guild sync.
- The combination "Flappy game + automatic open + leaderboard per route + guild only" is not on the pages I read. PuzzleMaster is the nearest (route records for a match-3 game).
- Your advantage is focus and visual quality: one game, one clean window, one leaderboard. Most competitors are packs or have a busy UI.

### 3.2 API facts

| Topic | Fact | Source |
|---|---|---|
| Client | Forever uses the modern (Mainline) UI architecture and most of the 12.1.5 API. The add-on folder is `World of Warcraft\_forever_\Interface\AddOns`. The TOC must have `## Interface: 16001`. | Forever add-on guide, Warcraft Wiki TOC page |
| Flight state | `UnitOnTaxi("player")` returns true when the player is on a flight path. | Warcraft Wiki |
| Flight start | No event says "flight started". `PLAYER_CONTROL_LOST` and `PLAYER_CONTROL_GAINED` fire for a flight, but also for other control loss. `UnitOnTaxi` can be late when these events fire. The known solution is a `hooksecurefunc("TakeTaxiNode", ...)` time stamp plus the control events. | WoWInterface forum thread |
| Taxi map | `TAXIMAP_OPENED` and `TAXIMAP_CLOSED` fire at the flight master. `NumTaxiNodes()`, `TaxiNodeName(i)`, `TaxiNodeGetType(i)` and `C_TaxiMap.GetAllTaxiNodes(uiMapID)` give the nodes. | Warcraft Wiki |
| Add-on messages | `C_ChatInfo.SendAddonMessage(prefix, message, "GUILD")` sends to guild members. Prefix: 16 characters maximum. Message: 255 characters maximum. The receiver must call `C_ChatInfo.RegisterAddonMessagePrefix(prefix)` and listen to `CHAT_MSG_ADDON`. | Warcraft Wiki |
| Throttle | All chat types have a throttle for each prefix. The wiki tells authors to use ChatThrottleLib or AceComm. | Warcraft Wiki |
| Trial accounts | In Forever 1.60.1, trial accounts cannot send add-on messages. | Warcraft Wiki patch notes |

## 4. Approaches

### 4.1 Leaderboard sync

| Option | How it works | Good | Bad |
|---|---|---|---|
| **A. Own records only (recommended for v1)** | Each client sends only its own best scores on the guild channel: one message for a new record, and a batch after login. Each client keeps all received records in SavedVariables. | Simple. A record always comes from its owner, so a third person cannot change it. | You see a member's scores only if you were online at the same time one time or more. |
| B. Gossip | Clients also send records of other members to fill gaps. | Full leaderboard for all members, also for offline players. | More messages. Needs conflict rules. A relayed record is less safe. |
| C. External server and companion app | An app reads SavedVariables and uploads the scores. | Global leaderboards, a web page. | Much more work. Each player must install an app. |

Recommendation: A for v1. Add B later if the guild finds gaps. C is out of scope.

### 4.2 Code base

| Option | Good | Bad |
|---|---|---|
| **Plain Lua + ChatThrottleLib (recommended)** | Small. Easy to read. Full control of the UI. | You write the options panel and events by hand. |
| Ace3 (AceAddon, AceComm, AceDB, AceSerializer) | Standard structure, profiles, serialisation. | Heavier. Not necessary for this data size. |

### 4.3 Fair scores on a route

The flight time limits the score. Good players can all get the same maximum on a short route. Options:

1. **Fixed course for each route (recommended).** The route key is the random seed, so the pipes are the same for all players on that route. The speed increases with time. Tie-break: the earlier date wins.
2. Random course each attempt. Simple, but less fair.
3. Weekly seed. The course changes each week and the leaderboard resets. Good for a later version.

## 5. Recommended design (v1)

### 5.1 Player flow

1. You talk to the flight master and select a destination.
2. The game window opens with the route name. The score panel is attached on the right and is open by default.
3. A countdown (3, 2, 1) starts. It shows "One chance on this flight", your best and the guild best for the route. Then the run starts. Click or press Space to flap.
4. During the run, the guild race strip at the bottom of the field shows the best of each guild member on this route. A flag on a pipe shows where a member's best ended. When you pass a member's best, a short message shows it. Your row in the score panel moves live.
5. You have one chance on each flight (D8). When you hit a pipe, the run ends and the score is saved. The field changes to the result view: your character portrait, the score of this run and the route best. There is no retry.
6. When you land, the run stops (if it did not end before). The score of the run counts. The window closes after a few seconds.
7. A new personal best goes to the guild immediately.

### 5.2 Window sketch

Decided with the UI prototype (ticket #25, 2026-12-10). Prototype: https://claude.ai/artifact/C5DT4NJ6MC3t4cAAm3wDKs (artboard "B+ bottom strip, result: avatar and scores").

```
+---------------------------------------------+---------------+
| Flappy Flight   Stormwind > Ironforge  1:12 X| Scores      < |
|                     12                      | SW > IF       |
|      ||          ||           ||            |  1 Thalendra 41|
|  >o              ||   [Kazzik 29]           |  2 Brogan    36|
|      ||                       ||            |  3 Joao      31|
|      ||          ||           ||            |  ...          |
| [ guild race strip: T  B  M  K   (o)  ... ] |               |
+---------------------------------------------+---------------+
        game 480 x 320 (6:4)                   panel 160 x 320
```

- Game window 480 x 320 (horizontal). Score panel 160 x 320, attached on the right, open by default, closable (the state is remembered).
- Guild race strip at the bottom of the field.
- Result view after a crash: it replaces the field (no pop-up): character portrait, run score, route best and name, one line with the guild rank.
- Everything uses native WoW elements: frames, fonts, textures, the player portrait and 3D models (D12).
- You can move the window. It keeps its position.

### 5.3 Modules

| File | Job |
|---|---|
| `FlappyFlight.toc` | Metadata, `## Interface: 16001`, `## SavedVariables: FlappyFlightDB`. |
| `Core.lua` | Start-up, events, slash command `/ff`, settings. |
| `Flight.lua` | Flight detection and route key. |
| `Game.lua` | Game loop, physics, collisions, score. No WoW UI calls except textures. |
| `Render.lua` | Window, bird, pipe texture pool, score text. |
| `Scores.lua` | Local database, ranking, clean-up. |
| `Sync.lua` | Guild messages (send, receive, validate). |
| `Board.lua` | Leaderboard panel. |
| `Libs/ChatThrottleLib` | Safe message send rate. |

### 5.4 Flight detection

Use three signals together (the same idea as SkyStack):

1. `hooksecurefunc("TakeTaxiNode", fn)`: save the time and the destination slot. Read the source node (`TaxiNodeGetType(i) == "CURRENT"`) and the destination node at this moment, because the taxi map closes after it.
2. `PLAYER_CONTROL_LOST` in 1 to 2 seconds after step 1: the flight started.
3. A check of `UnitOnTaxi("player")` each 0.5 seconds: backup for start and end.

End of flight: `PLAYER_CONTROL_GAINED` and `UnitOnTaxi` is false.
If the flight does not start in 10 seconds (no money, cancel), stop and close.

### 5.5 Route key

Use node IDs, not names. Names change with the client language, and a guild can have English and Portuguese clients.

- Key: `<sourceNodeID>-<destinationNodeID>`, for example `6-7`.
- Get the IDs from `C_TaxiMap.GetAllTaxiNodes(uiMapID)` (each node has `nodeID`, `slotIndex`, `name`).
- Show the local name in the UI.
- For a flight with stops, use the first node and the last node.

### 5.6 Game loop

- One frame with an `OnUpdate` script. Use a fixed time step (60 steps for each second) with an accumulator, so the physics are the same at 30 FPS and at 144 FPS.
- Bird: constant X, gravity, flap speed. Pipes: move left, gap size and gap position from a seeded random generator (write a small one in Lua; do not use `math.random`, because all clients must get the same course).
- Collisions: simple rectangle tests.
- Textures: a pool of about 8 pipe textures, used again and again.
- Input: mouse click on the window. For Space, use `EnableKeyboard(true)`, `OnKeyDown` and `SetPropagateKeyboardInput` so that only Space stays in the window. Do not change this in combat (`InCombatLockdown()`).
- Stop the loop when the window is hidden. The add-on must use no CPU when you do not fly.

### 5.7 Data model (SavedVariables)

Account-wide (`FlappyFlightDB`):

```lua
FlappyFlightDB = {
  version = 1,
  settings = { spaceToFlap = true, autoOpen = true, alerts = true, board = true,
               share = nil, pos = {...} },  -- share: nil until the first-login answer
  guilds = {
    ["GuildName-Realm"] = {
      ["6-7"] = {                       -- route key
        ["Player-Realm"] = { score = 27, ts = 1765300000, class = "MAGE", cv = 1 },
      },
    },
  },
  flightTimes = { ["6-7"] = 82.0 },     -- longest measured flight (ticket #9)
  routeNames = { ["6-7"] = "Sentinel Hill > Stormwind" },  -- local names
  lastRoute = "6-7",
  practiceBest = 0,
}
```

Each character (`FlappyFlightCharDB`): own bests `bests[routeKey] = { score, ts, cv }`, and the current flight `flight = { route, name, startedAt }` for a `/reload` in a flight (ticket #4).

Clean-up: when the guild roster loads, remove records of players who are not in the guild.

### 5.8 Sync protocol (option A)

Prefix: `FlappyFlight` (12 characters). Channel: `GUILD`. Messages go through ChatThrottleLib when a loaded add-on has it. Otherwise the add-on uses its own queue (1 message each second). A lost message is sent again after 30 s, 3 tries maximum (ticket #6).

| Message | Format | When |
|---|---|---|
| Record | `R|1|<cv>|<routeKey>|<score>|<ts>|<class>` | New personal best. |
| Batch | `B|1|<cv>|<class>|<routeKey>,<score>,<ts>;...` (255 bytes maximum for each message) | 15 to 45 seconds after login (random delay), when "share scores" is turned on, and 5 to 20 s after a Hello from a member (one time each minute maximum). |
| Hello | `H|1|<addonVersion>` | 3 to 8 s after login. Lets the UI show if a newer version exists. |
| Remove | `X|1` | "share scores" turned off, or "reset my scores" (ticket #12). |

Send Record, Batch and Hello only when "share scores" is on. Receive all messages also when it is off.

Receive rules:

- Accept a record only for the sender (the `sender` argument of `CHAT_MSG_ADDON`). Ignore your own messages.
- Keep the higher score. If the scores are equal, keep the earlier time.
- Ignore a record with another course version (`cv`).
- A record above the sanity limit is kept but hidden. It shows again when the limit changes (ticket #9).
- Remove: delete all records of the sender. Members who are offline keep the old records, because there is no server.
- Ignore a message with an unknown protocol version.

Honest limit: there is no server, so a guild member who edits the Lua can send a false score. For a guild game this is acceptable. The sanity limit stops the simple cases.

### 5.9 Settings (v1)

At the first login a Yes/No window asks "Share your scores with your guild?" (ticket #12).

Slash commands: `/ff` (help), `/ff play`, `/ff board` (also `/ff top`), `/ff share on|off`, `/ff alerts on|off`, `/ff auto on|off`, `/ff space on|off`, `/ff reset` (position), `/ff resetscores yes`. Phase 4 adds `/ff options` (the panel in Options > AddOns, ticket #22) and the setting `sound` (on or off).

## 6. Build phases

| Phase | Result | Done when |
|---|---|---|
| 0. Spike | A test add-on that prints "flight start", the route key and "flight end". | It is correct on 10 flights, including a cancel and a flight with stops. |
| 1. Game | The window and the game work with `/ff play`. | The game feels good at low and high FPS. |
| 2. Flight link | The game opens on takeoff and stops on landing. Local best for each route. | Scores stay after `/reload` and logout. |
| 3. Guild sync | Record, batch and hello messages. Leaderboard panel. | Two accounts in one guild see the scores of each other. |
| 4. Polish | Art, sound, animation, settings, "new record" moment. | You are satisfied with the look. |
| 5. Release | Package with BigWigs packager, publish on CurseForge and Wago. | Guild members install it from the CurseForge app. |

Tools: VS Code with the Lua language server and the WoW API extension, BugSack and BugGrabber for errors, `/reload` for a fast loop, a second account or a guild member for the sync test.

## 7. Items to test in the game (not confirmed by research)

1. Forever calls `TakeTaxiNode` from its flight map (the hook depends on it).
2. `C_TaxiMap.GetAllTaxiNodes` gives stable node IDs in Forever.
3. `PLAYER_CONTROL_LOST` timing after `TakeTaxiNode`.
4. `SetPropagateKeyboardInput` works during a flight, and Space does not go to the game.
5. The real throttle on the guild channel with a batch of 50 routes.
6. Modern-client add-on limits (for example in combat or in instances) do not block message receive in normal play.

## 8. Decisions (made on 2026-12-09)

| # | Topic | Decision |
|---|---|---|
| D1 | Client | Only WoW: Forever (interface 16001) for v1. |
| D2 | Route direction | Two leaderboards for each pair of cities (A to B and B to A are different). |
| D3 | Course | The same fixed course for each route. The route key is the seed. |
| D4 | Score on landing | The run stops and the score counts. |
| D5 | Sync depth | Option A: each client sends only its own records. Gossip can come later. |
| D6 | Name and character | Gryphon for Alliance, wyvern for Horde. "Flappy Flight" is the working name. |
| D7 | Audience | Your guild first. Public release on CurseForge and Wago after some weeks of guild use. |
| D8 | Attempts in one flight | One chance on each flight (changed 2026-12-10, ticket #25). No retry during a flight, because a retry takes flight time. Practice mode (`/ff play`) keeps retries. |
| D9 | Flights with stops | Route key uses the first node and the last node only. |
| D10 | Practice mode | `/ff play` uses a random course. Scores do not count. |
| D11 | Sanity limit | For each route, the client measures the flight time and calculates the maximum pipes for that time, plus 10%. Before a route is measured, the limit uses the reverse route, else the value for a 15 minute flight. Exact formula: ticket #9. |
| D12 | Visual style | Native WoW elements for everything: frames, fonts, textures, portrait and 3D models (changed 2026-12-10, ticket #25). No custom art. |
| D13 | Code location | A new private GitHub repository in your account (for example `flappy-flight`). |
| D14 | Record alert | When a guild member beats your best on a route, a short line shows in your own chat frame. A setting turns it off. |
| D15 | License | MIT. |
| D16 | Tests | You fly in the game. A guild member helps with the sync test in phase 3. |
| D17 | Game UI layout | Layout B: game 480 x 320 + score panel 160 x 320, open by default. Countdown 3-2-1 with "One chance on this flight". Guild race strip at the bottom. Result view (portrait, run score, route best) replaces the field after a crash. Ticket #25. |

Changes to the design because of these decisions:

- 5.7: add `flightTimes = { [routeKey] = seconds }` to `FlappyFlightDB` for the sanity limit (D11).
- 5.9: add the setting "record alert on or off" (D14).
- `UI/Window.lua`: in route mode, a crash ends the run for this flight (no "Click to try again"); show the result view (D8, D17). Practice mode keeps retries.
- 5.8 receive rules: when an accepted record beats your own best on that route, show the alert (D14).

## 9. Out of scope for v1

Global leaderboards, a web page, party or raid leaderboards, weekly resets, achievements, more games, other languages than English.
