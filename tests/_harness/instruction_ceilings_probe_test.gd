extends GameTest
## Harness probe for the verdicts of a frame check and its instruction twin
## (tools/test_log_gate.py, InstructionCounterTests): a few frames of an empty arena measured by
## `Perf.frame_stats`, their milliseconds replaced by made-up ones and the recorded ceilings by the
## probe's own, judged as a guard judges them. `GAME_TEST_CEILINGS` picks the case: unset, every
## figure is inside its budget and ceiling; `slow`, the milliseconds are over every budget; `over`,
## the worst frame and the figure over the idle lot are over their ceilings; `missing`, two checks
## have no ceiling; `premise`, a premise fails; `churn`, the joins of a joining and leaving crowd
## are over their ceiling and slow.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Churn := preload("res://tests/_perf/churn_probe.gd")
const CASE_VAR := "GAME_TEST_CEILINGS"
const LABEL := "ceiling probe"
const OVER := " over the idle lot"
const FRAMES := 12
const CHEAP_MS := 1.0
const SLOW_MS := 100.0
const OVER_BUDGET_MS := 4.0
## A ceiling (M) no frame of an empty arena reaches.
const HIGH := 1_000_000


func describe() -> Dictionary:
	return {
		"name": "Instruction ceilings probe",
		"tags": ["harness", "perf", "instructions"],
		"internal": true,
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	var stats := await Perf.frame_stats(t, FRAMES)
	var which := OS.get_environment(CASE_VAR)
	StaticLedger.override(Perf, &"ceilings", _ceilings(which))
	if which == "churn":
		_judge_churn(t, stats)
		return
	if which == "premise":
		t.check(false, "premise: the probe's own, which does not hold")
	var ms := SLOW_MS if which == "slow" else CHEAP_MS
	stats.merge({ "avg_ms": ms, "p95_ms": ms, "max_ms": ms }, true)
	Perf.within_frames(t, LABEL, stats)
	var over := { "avg_ms": ms, "instructions": stats["instructions"], "over": OVER }
	Perf.within_frame(t, LABEL, "avg", over, OVER_BUDGET_MS)


## The ceilings the case `which` is judged against.
static func _ceilings(which: String) -> Dictionary:
	var table := {
		LABEL: { "avg": HIGH, "p95": HIGH, "max": HIGH },
		LABEL + OVER: { "avg": HIGH },
		LABEL + " join": { "max": 0 },
		LABEL + " leave": { "max": HIGH },
	}
	if which == "over":
		table[LABEL]["max"] = 0
		table[LABEL + OVER]["avg"] = 0
	if which == "missing":
		table[LABEL].erase("p95")
		table.erase(LABEL + OVER)
	return table


## One join and one leave, every frame slow, judged as `perf/match_civilians_come_and_go` judges
## its own.
func _judge_churn(t: TestContext, stats: Dictionary) -> void:
	var slow: Array[float] = []
	slow.resize(FRAMES)
	slow.fill(SLOW_MS)
	stats["samples"] = slow
	var churn := Churn.new()
	churn.events.append({ "frame": 0, "what": "join", "how": "probe", "call_ms": 0.0 })
	churn.events.append({ "frame": 6, "what": "leave", "how": "probe", "call_ms": 0.0 })
	churn.judge(t, LABEL, stats)
