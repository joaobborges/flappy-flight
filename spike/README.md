# Flight-detection spike (phase 0)

This is a test add-on. It is not the real add-on. It writes log lines to the chat frame and to `FlappyFlightSpikeDB.log` (SavedVariables). It is for these tickets:

- #3 Fly 10 test flights with the spike
- #10 Test the guild message limits in game

## Install

1. Copy the folder `spike/FlappyFlightSpike` to `World of Warcraft\_forever_\Interface\AddOns\`.
2. Optional, for test M3: get `ChatThrottleLib.lua` from the WowAce project page (https://www.wowace.com/projects/chatthrottlelib). Put it in `FlappyFlightSpike\Libs\ChatThrottleLib\ChatThrottleLib.lua`. Add the line `Libs\ChatThrottleLib\ChatThrottleLib.lua` in the TOC, above `Spike.lua`. If another add-on of yours already loads ChatThrottleLib, you can skip this step.
3. Start the game. Make sure that "Flappy Flight Spike" is enabled in the add-on list. Install BugSack and BugGrabber to catch Lua errors.

## Commands

| Command | What it does |
|---|---|
| `/ffs nodes` | At the flight master: shows each node with its slot, type and nodeID. |
| `/ffs key` | Shows or hides the Space test window. |
| `/ffs times` | Shows the measured flight times for each route key. |
| `/ffs burst [n]` | Sends n (default 15) raw messages on GUILD and shows each result code. |
| `/ffs shared` | In a party: 10 messages on GUILD, then 5 on PARTY. |
| `/ffs ctl` | Sends 6 messages of 250 characters through ChatThrottleLib and shows the time of each callback. |
| `/ffs auto` | Turns on or off the automatic send at combat start and encounter start (on by default). |
| `/ffs log [n]` | Shows the last n log lines. |
| `/ffs clear` | Clears the log. |

## Checklist for ticket #3 (flight detection)

Do `/ffs clear` before you start. For each flight, look at the chat lines. After all flights, log out (this writes the SavedVariables file) and send me the file `WTF\Account\<ACCOUNT>\SavedVariables\FlappyFlightSpike.lua`. You can also copy the chat lines.

| # | Flight | What to check |
|---|---|---|
| F1 | A short flight (for example Ironforge to Thelsamar or a near node) | "TakeTaxiNode fired" shows nodeIDs that are not `nil`. "FLIGHT START" and "FLIGHT END" show. |
| F2 | The same route again | The route key is the same as F1. |
| F3 | The reverse of F1 | The route key is reversed (for example `6-7` and `7-6`). |
| F4 | A long flight | During the flight, press Space 3 times. The window counts 3, and your character does not jump. Then press M: the world map must open (other keys still work). |
| F5 | A flight with stops | The route key uses the first node and the last node. Only one START and one END show. |
| F6 | Open the map and select a destination, but cancel before takeoff (for example move away) | "NO FLIGHT in 10 s" shows. No START shows. |
| F7 | Try a flight with not enough money (use a second character if necessary) | "NO FLIGHT in 10 s" shows, or no TakeTaxiNode line. |
| F8 | Any flight, then `/reload` during the flight | After the reload, the UnitOnTaxi poll shows the flight state. Note what shows. |
| F9 | Any flight, then log out and in at the destination | Nothing is wrong after login. |
| F10 | Any flight on a different continent | NodeIDs are not `nil`. |

For each flight, note these times from the log (the `+x.xxs` value is the time after TakeTaxiNode):

- When `PLAYER_CONTROL_LOST` shows.
- When `UnitOnTaxi changed to true` shows.
- Which signal gave "FLIGHT START" and "FLIGHT END".

Also check: at the next login, `/ffs nodes` at the same flight master shows the same nodeIDs.

## Checklist for ticket #10 (guild message limits)

A second person with the spike in your guild helps: they see "RECEIVED" lines. Without a second person, the send results are still useful.

| # | Test | What to check |
|---|---|---|
| M1 | `/ffs burst 15` in a city | The summary line. Expected: about 10 results `0(Success)`, then throttle results. |
| M2 | In a party, `/ffs shared` | Do the 5 PARTY messages get throttle results? If yes, the allowance is shared. |
| M3 | `/ffs ctl` in a city. Then `/reload` and do `/ffs ctl` at once. Then `/ffs burst 15` and `/ffs ctl` at once. | The callback times and `didSend` for each case. |
| M4 | Go into a dungeon and pull a boss. Auto send fires at encounter start. | The "AUTO send at encounter" result code. The second person notes if they get the message. |
| M5 | Start a fight in the open world. Auto send fires at combat start. | The "AUTO send at combat" result code. |
