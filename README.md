# Flappy Flight

A World of Warcraft: Forever add-on. When you take a flight path, a window opens with a Flappy Bird style game. Each route has its own leaderboard. The leaderboard shows only guild members who use the add-on.

Status: **build phase 1 (Game)**. The game works with `/ff play`. The flight link (phase 2) and the guild sync (phase 3) are not done yet. The design is in [docs/plan.md](docs/plan.md). The decisions are in the closed GitHub issues; start at the issue with the label `wayfinder:map`.

License: MIT.

## Repo structure

```
FlappyFlight/         the add-on folder (this goes in Interface/AddOns)
  FlappyFlight.toc
  Core/               start, events, saved data, /ff command, debug tools
  Game/               game simulation (pure Lua, no WoW API)
  UI/                 game window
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
   - macOS: `ln -s "$PWD/FlappyFlight" "/Applications/World of Warcraft/_forever_/Interface/AddOns/FlappyFlight"`
   - Windows (no admin needed): `mklink /J "<WoW folder>\_forever_\Interface\AddOns\FlappyFlight" "%CD%\FlappyFlight"`
3. Start the game. Type `/reload` after each code change.
4. Before each commit, run from the repo root:
   - `luacheck .`
   - `lua5.1 tools/test/sim.lua`
   - `lua5.1 tools/test/ui.lua`

## Commands

| Command | What it does |
|---|---|
| `/ff play` | Practice game. A random course each run. The score does not count for the leaderboard. |
| `/ff space on` / `off` | Space flaps while the window shows. On by default. A mouse click always flaps. |
| `/ff reset` | Move the window back to the center of the screen. |
| `/ff debug on` / `off` | Log the route key at each flight, and show an FPS line under the game. |
| `/ff fps 30` / `off` | Limit the frame rate to test the game at low FPS, then restore it. |

Shift-drag the window to move it. Escape or the X button closes it.

## Phase 1 test checklist (in game)

1. Type `/ff play`. The window opens in the center of the screen. Play 3 runs. Does it feel the same as the prototype preset `chosen`?
2. Type `/ff debug on` and `/ff fps 30`. Play 3 runs. Then `/ff fps off` and play 3 runs at your normal FPS. Does the game feel the same?
3. Press Space during a run. The character must not jump. Press M: the world map must open.
4. Type `/ff space off`. Space must make the character jump again, and a click still flaps. Type `/ff space on`.
5. Shift-drag the window, `/reload`, `/ff play`: the window is at the new place. `/ff reset` moves it to the center.
6. With `/ff debug on`, take one flight. Write the route key from the chat. After a new login, take the same flight. The route key must be the same (ticket #4, item 5).
