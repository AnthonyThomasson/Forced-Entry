extends GameTest
## Harness probe for a frame guard's instruction lines (tools/test_log_gate.py): a few frames of an
## empty arena measured by `Perf.frame_stats` and reported by `Perf.within_frames`, the
## milliseconds replaced by cheap made-up ones, so its verdict turns on the counter alone. A second
## report is of frame times `frame_stats` did not sample, as `perf/render_3d_post_cost` makes.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const FRAMES := 5
const CHEAP_MS := { "avg_ms": 1.0, "p95_ms": 1.0, "max_ms": 1.0 }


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
	stats.merge(CHEAP_MS, true)
	Perf.within_frames(t, "counter probe", stats)
	Perf.within_frames(t, "own stats probe", CHEAP_MS.duplicate())
