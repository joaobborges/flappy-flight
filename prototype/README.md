# PROTOTYPE: game feel (/ff play)

Throwaway code for the ticket "Prototype the game feel with /ff play" (#8).
It is not the real add-on. Do not merge this branch into main.

The question: which gravity, flap speed, pipe speed, pipe spacing and gap size make the game feel good in the window, at low and high FPS?

Update 2026-12-09: Joao chose floaty physics with a harder course (preset `chosen`: gap 105, speedUp 2.5, maxSpeed 170, margin 30), and a horizontal window. The window is now 500 x 360 (play field 480 x 280), not 260 x 440. A lower field gives less up and down movement between gaps, so the game is easier. A bot test showed 480 x 230 as too easy; 480 x 280 is near the old difficulty (bot average 37 to 40, old tall window 32 to 34).

## Install (same setup as Forever BiS)

1. Clone the repo and check out the branch `prototype/game-feel`.
2. Make a symbolic link from the game to the prototype folder, so a `/reload` loads each change:
   - macOS: `ln -s "$PWD/prototype/FlappyFlightFeel" "/Applications/World of Warcraft/_forever_/Interface/AddOns/FlappyFlightFeel"`
   - Windows (no admin needed): `mklink /J "<WoW folder>\_forever_\Interface\AddOns\FlappyFlightFeel" "%CD%\prototype\FlappyFlightFeel"`
3. Start the game or type `/reload`. The chat shows "FF feel: loaded".
4. Type `/ff play`. Shift-drag the window to move it.

## Checks outside the game

Run from the repo root:

- `lua5.1 prototype/test/sim.lua` (same seed gives the same course, a bot plays each preset at 30 and 144 FPS)
- `cd prototype && luacheck .`

## Commands

| Command | What it does |
|---|---|
| `/ff play` | Open the window, or start a new run. |
| `/ff preset chosen`, `classic`, `floaty`, `snappy` | Load a preset. `chosen` is the default. |
| `/ff set <name> <value>` | Change one value. Example: `/ff set gap 115`. |
| `/ff show` | Show all values and the maximum pipes for each second. |
| `/ff seed 42` / `/ff seed off` | Fixed course or random course. |
| `/ff fps 30` / `/ff fps off` | Limit the frame rate to test low FPS, then restore it. |
| `/ff runs` / `/ff clear` | Show the last 10 runs / delete the saved runs. |

Values (pixels and seconds): `gravity`, `flap` (up speed after a click), `maxFall`, `speed` (pipe speed at start), `speedUp` (speed added for each pipe), `maxSpeed`, `spacing` (distance between pipes), `gap`, `birdX`, `birdSize`, `pipeW`, `firstPipe`, `margin` (smallest distance from the gap to the top or bottom).

The values stay after `/reload` (SavedVariables `FlappyFlightFeelDB`).

## Test checklist

1. Play 3 runs with each preset (`classic`, `floaty`, `snappy`). Write which preset feels best.
2. Change the best preset with `/ff set` until it feels good. Try `gap`, `flap` and `speed` first.
3. Play 3 runs with `/ff fps 30`, then 3 runs with `/ff fps off` (your normal FPS, best 120 or more). Does the game feel the same?
4. Is the start too easy or too hard? Is the game too hard after 30 pipes (top speed)?
5. Does Space work? Do other keys (for example W, Enter) still work when the window is open?
6. Type `/ff show` and `/ff runs` and send the output (or a screenshot) in the thread.

## What a bot measured (outside the game, 20 courses each)

| Preset | Bot average score | Pipes for each second (bot) | Max pipes for each second |
|---|---|---|---|
| floaty | 81 to 85 | 0.78 | 0.875 |
| classic | 33 to 44 | 0.89 to 0.94 | 1.133 |
| snappy | 20 to 22 | 1.05 to 1.08 | 1.429 |

Max pipes for each second = `maxSpeed / spacing`. The sanity limit ticket (#9) uses this number.
The same seed gives the same course (checked). The physics use a fixed step of 1/60 second, so a frame rate change does not change the course or the forces.
