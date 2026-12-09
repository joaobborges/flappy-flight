# PROTOTYPE: game feel (/ff play)

Throwaway code for the ticket "Prototype the game feel with /ff play" (#8).
It is not the real add-on. Do not merge this branch into main.

The question: which gravity, flap speed, pipe speed, pipe spacing and gap size make the game feel good in a 260 x 440 window, at low and high FPS?

## Install

1. Copy the folder `prototype/FlappyFlightFeel` to `World of Warcraft/_classic_era_/Interface/AddOns/` (use the AddOns folder of your Forever client).
2. Start the game or type `/reload`. The chat shows "FF feel: loaded".
3. Type `/ff play`. Shift-drag the window to move it.

## Commands

| Command | What it does |
|---|---|
| `/ff play` | Open the window, or start a new run. |
| `/ff preset classic`, `floaty`, `snappy` | Load one of the three presets. |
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
