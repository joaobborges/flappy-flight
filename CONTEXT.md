# Updraft

Glossary for the Updraft add-on (WoW: Forever).

## Terms

**Updraft**: The name of the add-on: a flap game for flight paths, with a guild leaderboard for each route. Folder `Updraft`, commands `/ff` and `/updraft`, sync prefix `Updraft` (ticket #18).

**Flappy Flight**: Former working name. Do not use it. The spike and prototype add-ons (FlappyFlightSpike, FlappyFlightFeel) keep it because they are test add-ons only.

**Route**: One flight path from a source flight master to a destination. A route has a direction: A to B and B to A are two routes.

**Route key**: The text `<source nodeID>-<destination nodeID>`, for example `4-2`. For a flight with stops, the source is the first node and the destination is the last node.

**Course**: The pipes of a run: their gap positions and the speed ramp. A route has a fixed course: the route key gives the seed.

**Course version (cv)**: A number that changes when the course constants or the course generator change. Records with another course version do not count.

**Run**: One game from the first flap to a crash or the landing. A flight has one run (one chance). Practice can have many runs.

**Practice**: A game with `/ff play`, not on a flight. It uses a random course. The score does not count for the leaderboard.

**Flap**: One click or one Space press. The bird goes up.

**Sanity limit**: The highest score that the add-on accepts for a route: the possible pipes in the flight time x 1.1.

**Best**: The highest score of a character on a route, with the time it was made. Only the best goes to the guild.

**Personal best**: Your own best on a route. A run that beats it is a new personal best.

**Route record**: The highest best of all guild members on a route.

**Flight time**: The measured time of a flight on a route, from the start to the landing. The add-on keeps the longest. It sets the sanity limit.

**Share scores**: The setting that lets the add-on send your bests to the guild. When it is off, you still see the guild scores.

**Record alert**: A chat line when a guild member beats your best on a route.

**Countdown**: The 3 seconds after the flight start, before the run can start. It tells the player that a flight has one chance.

**Race strip**: The bar at the bottom of the field. It shows the best of each guild member on the route and your live score.

**Flag**: A mark on the obstacle where a guild member's best ended.

**Result view**: The view that replaces the field when the run ends (crash or landing): portrait, run score, route record and guild rank.

**Solo**: The state of a character that is not in a guild. Flights start runs and personal bests are kept as usual, but nothing is sent or received. The leaderboard shows "Solo" and only your own bests.

**Guild test**: The test of the add-on with guild members before the public release. Step A: Joao and one member with a checklist. Step B: all members who want to test, at least 2 weeks on the last phase 4 build.
