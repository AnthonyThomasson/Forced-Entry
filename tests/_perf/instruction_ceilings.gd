extends RefCounted
## The recorded instruction ceilings of the headless frame-loop guards (#356): the most
## main-thread instructions (M) a frame may retire, by the exact label and metric of its `PERF`
## line. A figure that is a difference carries what it is over in its label. `Perf.within_frame`
## holds a guard to them (perf-instructions.md); a check with no entry fails.
##
## A ceiling is today's ms budget times the guard's instructions per ms of that metric, rounded
## down to a whole M, and moves only by recalibration or the user's decision.
##
## PROVISIONAL: the values below are placeholders to be replaced from ten `--quiet` plays. They
## come from three quiet pilot plays (c4f6273c, M2 Max, 2027-01-01). `idle crowd` and
## `furniture pile resting`, whose instructions the pilot did not print, come from three plays on
## a loaded machine. The fleet's two figures over the idle lot use its rolling average rate, the
## joins and leaves the come-and-go window's worst-frame rate.

const MILLIONS := {
	"5v5 match": { "avg": 168, "p95": 207, "max": 425 },
	"10v10 match": { "avg": 165, "p95": 217, "max": 393 },
	"10v10 opening": { "avg": 163, "p95": 185, "max": 432 },
	"grenades in a 5v5 match": { "avg": 167, "p95": 242, "max": 348 },
	"civilian match": { "avg": 194, "p95": 244, "max": 350 },
	"10v10 match, viewed NPC": { "avg": 192, "p95": 266, "max": 392 },
	"come and go join": { "max": 387 },
	"come and go leave": { "max": 387 },
	"vehicle fleet rolling": { "avg": 194, "p95": 223, "max": 324 },
	"vehicle fleet rolling over the idle lot": { "avg": 46 },
	"vehicle fleet resting over the idle lot": { "avg": 46 },
	"ambush order": { "avg": 169, "p95": 204, "max": 506 },
	"npc crowd": { "avg": 188, "p95": 253, "max": 383 },
	"gunfire": { "avg": 196, "p95": 237, "max": 344 },
	"hit overload": { "avg": 191, "p95": 212, "max": 323 },
	"idle crowd": { "avg": 148 },
	"crowd fall": { "avg": 263, "p95": 316, "max": 633 },
	"furniture pile moving": { "avg": 155, "p95": 269, "max": 436 },
	"furniture pile resting": { "avg": 46 },
	"frag and stun burst": { "avg": 204, "p95": 241, "max": 361 },
}
