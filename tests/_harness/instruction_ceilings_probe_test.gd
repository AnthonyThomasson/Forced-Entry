extends GameTest
## Harness probe for the verdicts of a frame check and its instruction twin
## (tools/test_log_gate.py, InstructionCounterTests): a few frames of an empty arena measured by
## `Perf.frame_stats`, their milliseconds and instruction counts replaced by made-up ones and the
## recorded ceilings by the probe's own, judged as a guard judges them. The counter's state is its
## own, so without a counter the made-up counts go unjudged. `GAME_TEST_CEILINGS` picks the case:
## unset, every figure is inside its budget and ceiling; `slow`, the milliseconds are over every
## budget; `over`, the p95, the worst frame and the figure over the idle lot are over their
## ceilings; `missing`, two checks have no ceiling; `premise`, a premise fails; `churn`, every
## frame is slow and the joins of a joining and leaving crowd are over their ceiling.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Churn := preload("res://tests/_perf/churn_probe.gd")
const CASE_VAR := "GAME_TEST_CEILINGS"
const LABEL := "ceiling probe"
const OVER := " over the idle lot"
const FRAMES := 12  # FRAME_M's
const CHEAP_MS := 1.0
const SLOW_MS := 100.0
const OVER_BUDGET_MS := 4.0
## The made-up instructions (M): a figure of its own for each metric, and one for the difference
## over the idle lot.
const AVG_M := 10.0
const P95_M := 20.0
const MAX_M := 30.0
const OVER_M := 40.0
## And one of its own for each frame: a join's own and the two after are frames 0 to 2, a leave's 6
## to 8, and the window's largest is the frame after the join's last.
const FRAME_M: Array[float] = [11, 12, 13, 30, 25, 26, 23, 22, 21, 27, 28, 29]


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
	_make_up_counts(stats["instructions"])
	StaticLedger.override(Perf, &"ceilings", _ceilings(which))
	if which == "churn":
		_judge_churn(t, stats)
		return
	if which == "premise":
		t.check(false, "premise: the probe's own, which does not hold")
	var ms := SLOW_MS if which == "slow" else CHEAP_MS
	stats.merge({ "avg_ms": ms, "p95_ms": ms, "max_ms": ms }, true)
	Perf.within_frames(t, LABEL, stats)
	var counted: Dictionary = stats["instructions"].merged({ "avg": OVER_M * 1e6 }, true)
	var over := { "avg_ms": ms, "instructions": counted, "over": OVER }
	Perf.within_frame(t, LABEL, "avg", over, OVER_BUDGET_MS)


## Replace the counts of a `frame_stats` result's `instructions` with the made-up ones.
static func _make_up_counts(counted: Dictionary) -> void:
	var samples: Array[float] = []
	for millions in FRAME_M:
		samples.append(millions * 1e6)
	counted.merge({
		"avg": AVG_M * 1e6,
		"p95": P95_M * 1e6,
		"max": MAX_M * 1e6,
		"samples": samples,
	}, true)


## The ceilings the case `which` is judged against.
static func _ceilings(which: String) -> Dictionary:
	var table := {
		LABEL: { "avg": 15, "p95": 25, "max": 35 },
		LABEL + OVER: { "avg": 45 },
		LABEL + " join": { "max": 12 },
		LABEL + " leave": { "max": 24 },
	}
	if which == "over":
		# between the figures, so that a metric judged on another's fails or passes wrongly
		table[LABEL] = { "avg": 15, "p95": 15, "max": 25 }
		table[LABEL + OVER]["avg"] = 35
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
