extends RefCounted
## Shared by the two guards of what a civilian's join or leave costs a frame (#345,
## `perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`). Not a test. A guard does its
## joins and leaves through `join` and `leave` from `Perf.frame_stats`'s `each`, then `judge`s the
## frames: the judged ones are each join's or leave's own and the `AFTER` after it; every other
## measured frame is a plain one, reported beside them. With the worst frames and what ran in each
## (`--verbose`), a red run shows whether only join and leave frames were slow. The worst join and
## the worst leave frame are each judged by `Perf.within_frame`: main-thread instructions where
## they are counted, ms where they are not or the run is quiet (perf-instructions.md).

const Perf := preload("res://tests/_perf/perf_probe.gd")
## How many frames after a join's or leave's own are judged with it.
const AFTER := 2

## The joins and leaves, in order: `{ frame, what, how, call_ms }`.
var events: Array[Dictionary] = []


## One civilian joins `crowd` in the measured frame `frame`, on a drawn spot or exactly `at`;
## `how` names the kind in the report. Returns it (null: none joined, nothing noted).
func join(crowd: MatchCivilians, frame: int, how: String, at := Vector2.INF) -> Node2D:
	var came: Array = [null]
	var call_ms := Perf.time_ms(func() -> void: came[0] = crowd.join(at))
	if came[0] != null:
		events.append({ "frame": frame, "what": "join", "how": how, "call_ms": call_ms })
	return came[0]


## `civilian` leaves `crowd` in the measured frame `frame`.
func leave(crowd: MatchCivilians, frame: int, how: String, civilian: Node2D) -> void:
	var call_ms := Perf.time_ms(func() -> void: crowd.leave(civilian))
	events.append({ "frame": frame, "what": "leave", "how": how, "call_ms": call_ms })


## How many joins or leaves (`what`) of the kind `how` there were.
func count(what: String, how: String) -> int:
	return events.filter(
		func(e: Dictionary) -> bool: return e["what"] == what and e["how"] == how,
	).size()


## Report the frames of `stats` (`Perf.frame_stats`) as `PERF <label> ...` lines, the late nav
## bakes, the worst frames and the instructions among them, and check that no join or leave frame,
## nor the `AFTER` after it, is over `Perf.SMOOTH_MAX_MS` or its instruction ceiling.
func judge(t: TestContext, label: String, stats: Dictionary) -> void:
	Perf.log_late_bakes(label)
	Perf.report_worst(label, stats)
	Perf.report_instructions(t, label, stats)
	var samples: Array = stats["samples"]
	GameLog.say("PERF %s max ms/frame %.2f (the window, no budget)" % [label, _at(samples, 1.0)])
	var judged := {}
	for event: Dictionary in events:
		for offset in AFTER + 1:
			judged[int(event["frame"]) + offset] = true
	if not t.require(
			not judged.is_empty()
				and judged.size() == events.size() * (AFTER + 1)
				and judged.keys().max() < samples.size(),
			"premise: each join and leave has its own %d frames in the window" % (AFTER + 1),
	):
		return
	var plain_frames := range(samples.size()).filter(
		func(f: int) -> bool: return not judged.has(f),
	)
	var plain := plain_frames.map(func(f: int) -> float: return samples[f])
	var beside := "plain frames: %d, median %.1f, p95 %.1f, max %.1f ms" % [
		plain.size(), _at(plain, 0.5), _at(plain, 0.95), _at(plain, 1.0),
	]
	GameLog.say("PERF %s %s" % [label, beside])
	_report_counts(label, "plain frames", stats, plain_frames)
	for what: String in ["join", "leave"]:
		_judge_kind(t, label, what, stats, beside)


## `judge`'s report and check for the joins or the leaves (`what`).
func _judge_kind(
	t: TestContext,
	label: String,
	what: String,
	stats: Dictionary,
	beside: String,
) -> void:
	var mine := events.filter(func(e: Dictionary) -> bool: return e["what"] == what)
	if not t.require(not mine.is_empty(), "premise: there were %ss" % what):
		return
	var calls: Array = mine.map(func(e: Dictionary) -> float: return e["call_ms"])
	GameLog.say("PERF %s %s calls: %d, median %.2f, max %.2f ms" % [
		label, what, mine.size(), _at(calls, 0.5), _at(calls, 1.0),
	])
	var worst := 0.0
	var worst_is := ""
	var over := 0
	for offset in AFTER + 1:
		var times: Array = []
		for event: Dictionary in mine:
			var frame := int(event["frame"]) + offset
			var ms: float = stats["samples"][frame]
			times.append(ms)
			var named := "%s %s at frame %d, +%d: %.1f ms" % [
				what, event["how"], event["frame"], offset, ms,
			]
			if ms > worst:
				worst = ms
				worst_is = named
			if ms > Perf.SMOOTH_MAX_MS:
				over += 1
				GameLog.say("PERF %s over: %s" % [label, named])
		GameLog.say("PERF %s %s frames +%d: median %.1f, max %.1f ms" % [
			label, what, offset, _at(times, 0.5), _at(times, 1.0),
		])
		var frames := mine.map(func(e: Dictionary) -> int: return int(e["frame"]) + offset)
		_report_counts(label, "%s frames +%d" % [what, offset], stats, frames)
	Perf.within_frame(t, label + " " + what, "max", {
		"max_ms": worst,
		"instructions": stats["instructions"].merged(_most_counted(stats, mine), true),
		"detail": " (of each %s frame and the %d after, %d are over in ms; the slowest %s; %s)"
			% [what, AFTER, over, worst_is, beside],
	}, Perf.SMOOTH_MAX_MS)


## The most instructions the main thread retired in one of the judged frames of the joins or leaves
## `mine`, as `Perf.within_frame` judges them: `{ max, detail }`, `detail` naming that frame (0 and
## "" where none are counted).
static func _most_counted(stats: Dictionary, mine: Array) -> Dictionary:
	var counted: Dictionary = stats["instructions"]
	var most := { "max": 0.0, "detail": "" }
	if counted["state"] != Perf.Instructions.State.WORKING:
		return most
	for event: Dictionary in mine:
		for offset in AFTER + 1:
			var retired: float = counted["samples"][int(event["frame"]) + offset]
			if retired > most["max"]:
				most["max"] = retired
				most["detail"] = " (the most in %s %s at frame %d, +%d)" % [
					event["what"], event["how"], event["frame"], offset,
				]
	return most


## Report the median and max of the main thread's instructions in the frames `frames` of `stats`,
## named `which`: no budget, no verdict. Nothing where there are no counts (windowed, off the Mac)
## or the counter broke: `Perf.report_instructions` has said which.
static func _report_counts(label: String, which: String, stats: Dictionary, frames: Array) -> void:
	var counted: Dictionary = stats["instructions"]
	if counted["state"] != Perf.Instructions.State.WORKING:
		return
	var millions := frames.map(func(f: int) -> float: return counted["samples"][f] / 1e6)
	GameLog.say("PERF %s %s main-thread instructions/frame: median %.3f, max %.3f M (no budget)" % [
		label, which, _at(millions, 0.5), _at(millions, 1.0),
	])


## The value `share` of the way up `values` (0.5 the median, 1 the largest), 0 for none.
static func _at(values: Array, share: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(sorted.size() - 1, int(sorted.size() * share))]
