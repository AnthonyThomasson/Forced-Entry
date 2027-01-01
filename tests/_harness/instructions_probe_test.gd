extends GameTest
## Harness probe for a frame guard's instruction lines (tools/test_log_gate.py): a few frames of an
## empty arena measured by `Perf.frame_stats` and reported by `Perf.within_frames`, the
## milliseconds replaced by cheap made-up ones and its ceilings ones no frame reaches, so its
## verdict turns on the counter alone. A second report is of frame times `frame_stats` did not
## sample, as `perf/render_3d_post_cost` makes.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Instructions := preload("res://tests/_perf/instruction_counter.gd")
const FRAMES := 5
const CHEAP_MS := { "avg_ms": 1.0, "p95_ms": 1.0, "max_ms": 1.0 }
## A ceiling (M) no frame of an empty arena reaches.
const HIGH := 1_000_000


func describe() -> Dictionary:
	return {
		"name": "Instruction counter probe",
		"tags": ["harness", "perf", "instructions"],
		"internal": true,
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	var stats := await Perf.frame_stats(t, FRAMES)
	await Perf.frame_stats(t, FRAMES)  # a second window: a broken counter is still said once
	stats.merge(CHEAP_MS, true)
	var high := { "avg": HIGH, "p95": HIGH, "max": HIGH }
	StaticLedger.override(Perf, &"ceilings", { "counter probe": high })
	Perf.within_frames(t, "counter probe", stats)
	Perf.within_frames(t, "own stats probe", CHEAP_MS.duplicate())
	_check_traced(t, stats["instructions"])


## Where the counter works, each of the three is traced too, in millions.
func _check_traced(t: TestContext, counted: Dictionary) -> void:
	if counted["state"] != Instructions.State.WORKING:
		return
	for metric: String in ["avg", "p95", "max"]:
		var label := "counter probe %s main-thread instructions/frame M" % metric
		var series: Array = t.bundle.traces.get(label, [])
		var kept := series.size() == 1 and absf(series[0][1] - counted[metric] / 1e6) < 0.01
		t.check(kept, "the %s count is traced (%s)" % [metric, series])
