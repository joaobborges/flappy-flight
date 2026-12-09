# Flappy Flight

Glossary for the Flappy Flight add-on (WoW: Forever).

## Terms

**Route**: One flight path from a source flight master to a destination. A route has a direction: A to B and B to A are two routes.

**Route key**: The text `<source nodeID>-<destination nodeID>`, for example `4-2`. For a flight with stops, the source is the first node and the destination is the last node.

**Course**: The pipes of a run: their gap positions and the speed ramp. A route has a fixed course: the route key gives the seed.

**Course version (cv)**: A number that changes when the course constants or the course generator change. Records with another course version do not count.

**Run**: One game from the first flap to a crash or the landing. You can play many runs in one flight.

**Practice**: A game with `/ff play`, not on a flight. It uses a random course. The score does not count for the leaderboard.

**Flap**: One click or one Space press. The bird goes up.

**Sanity limit**: The highest score that the add-on accepts for a route: the possible pipes in the flight time x 1.1.

**Best**: The highest score of a character on a route, with the time it was made. Only the best goes to the guild.

**Flight time**: The measured time of a flight on a route, from the start to the landing. The add-on keeps the longest. It sets the sanity limit.

**Share scores**: The setting that lets the add-on send your bests to the guild. When it is off, you still see the guild scores.

**Record alert**: A chat line when a guild member beats your best on a route.
