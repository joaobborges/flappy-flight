# Updraft

A flap game for flight paths, with a guild leaderboard for each route. A World of Warcraft: Forever add-on. When you take a flight path, a window opens with a flap game. Each route has its own leaderboard. The leaderboard shows only guild members who use the add-on.

Status: **build phase 4 (Polish)**: native art (taxi model, tree models, login-screen sky) is in. The game opens at takeoff, each route has a fixed course and a guild leaderboard in a side panel. Polish (phase 4) and release (phase 5) are not done yet. The design is in [docs/plan.md](docs/plan.md). The decisions are in the closed GitHub issues; start at the issue with the label `wayfinder:map`.

License: MIT.

## Repo structure

```
Updraft/              the add-on folder (this goes in Interface/AddOns)
  Updraft.toc
  Core/               start, events, saved data, /ff and /updraft commands, debug tools
  Game/               game simulation (pure Lua), scores, flight detection
  Sync/               guild messages
  UI/                 game window, leaderboard panel, share setting
tools/test/           plain-Lua tests with WoW stubs
spike/                flight-detection spike (phase 0, test only)
docs/plan.md          project plan
CONTEXT.md            glossary
.luacheckrc           lint rules
.pkgmeta              release packager rules
```

## Development setup

1. Clone the repo.
2. Make a symbolic link from the game to the add-on folder, so a `/reload` loads each change:
   - macOS: `ln -s "$PWD/Updraft" "/Applications/World of Warcraft/_forever_/Interface/AddOns/Updraft"`
   - Windows (no admin needed): `mklink /J "<WoW folder>\_forever_\Interface\AddOns\Updraft" "%CD%\Updraft"`
3. Start the game. Type `/reload` after each code change.
4. Before each commit, run from the repo root:
   - `luacheck .`
   - `lua5.1 tools/test/sim.lua`
   - `lua5.1 tools/test/ui.lua`
   - `lua5.1 tools/test/link.lua`

## Commands

All commands also work with `/updraft` in place of `/ff`.

| Command | What it does |
|---|---|
| `/ff play` | In a flight: play the route. On the ground: practice game, random course, the score does not count. |
| `/ff board` | Show or hide the guild leaderboard (also `/ff top`). |
| `/ff share on` / `off` | Share your scores with your guild. The add-on asks at the first login. |
| `/ff alerts on` / `off` | A chat line when a guild member beats your best. On by default. |
| `/ff auto on` / `off` | Open the game at takeoff. On by default. |
| `/ff space on` / `off` | Space flaps while the window shows. On by default. A mouse click always flaps. |
| `/ff reset` | Move the window back to the center of the screen. |
| `/ff resetscores yes` | Delete all your scores on this character. |
| `/ff debug on` / `off` | Log the route key at each flight, and show an FPS line under the game. |
| `/ff fps 30` / `off` | Limit the frame rate to test the game at low FPS, then restore it. |

Shift-drag the window to move it. The leaderboard panel moves with it. Escape or the X button closes it.

## ChatThrottleLib

The add-on uses ChatThrottleLib when another loaded add-on has it. Otherwise it sends 1 message each second with its own queue. For the release (phase 5), add the `Libs/ChatThrottleLib` external from the WowAce SVN trunk to `.pkgmeta` and the TOC (ticket #5).

## Phase 2 and 3 test checklist (in game)

1. Delete the old `FlappyFlight` folder in `Interface/AddOns`. Disable FlappyFlightFeel and FlappyFlightSpike. Log in. A window asks "Share your scores with your guild?". Click Yes.
2. Take a flight. The game opens at takeoff with the route name, and the leaderboard panel is on its right. Play some runs.
3. Land. The run stops, a chat line shows your best, and the window closes after 5 s.
4. Take the same flight again: the course is the same. `/reload` during the flight: the game opens again.
5. On the ground, type `/ff board`: the panel shows your route and your score.
6. Close the panel with its X during a game. Next flight: only the game opens, with a "Leaderboard" button.
7. Sync test with a guild member (both with the add-on and share on): each of you flies one route. You see the score of the other in the panel, and a chat alert when the other beats your best.
8. `/ff share off`: the guild member no longer sees your scores (if they are online). Your row shows "(not shared)".
