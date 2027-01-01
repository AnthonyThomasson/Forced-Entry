extends RefCounted
## The recorded instruction ceilings of the headless frame-loop guards (#356): the most
## main-thread instructions (M) a frame may retire, by the exact label and metric of its `PERF`
## line. A figure that is a difference carries what it is over in its label. `Perf.within_frame`
## holds a guard to them (perf-instructions.md); a check with no entry fails.
##
## A ceiling is the ms budget at calibration times the guard's instructions per ms of that metric,
## rounded down to a whole M, and moves only by recalibration or the user's decision. Calibrated on
## 2027-01-01 at 5ec450d1 (M2 Max) from ten quiet samples a guard (ADR 0024).

const MILLIONS := {
	"5v5 match": { "avg": 165, "p95": 211, "max": 422 },
	"10v10 match": { "avg": 160, "p95": 216, "max": 381 },
	"10v10 opening": { "avg": 157, "p95": 178, "max": 409 },
	"grenades in a 5v5 match": { "avg": 162, "p95": 246, "max": 344 },
	"civilian match": { "avg": 185, "p95": 232, "max": 328 },
	"10v10 match, viewed NPC": { "avg": 184, "p95": 259, "max": 376 },
	"come and go join": { "max": 376 },
	"come and go leave": { "max": 376 },
	"vehicle fleet rolling": { "avg": 186, "p95": 213, "max": 333 },
	"vehicle fleet rolling over the idle lot": { "avg": 44 },
	"vehicle fleet resting over the idle lot": { "avg": 44 },
	"ambush order": { "avg": 162, "p95": 194, "max": 498 },
	"npc crowd": { "avg": 181, "p95": 246, "max": 405 },
	"gunfire": { "avg": 182, "p95": 212, "max": 342 },
	"hit overload": { "avg": 179, "p95": 185, "max": 299 },
	"idle crowd": { "avg": 165 },
	"crowd fall": { "avg": 255, "p95": 312, "max": 645 },
	"furniture pile moving": { "avg": 150, "p95": 247, "max": 375 },
	"furniture pile resting": { "avg": 42 },
	"frag and stun burst": { "avg": 196, "p95": 211, "max": 340 },
}
