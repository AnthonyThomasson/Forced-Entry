extends RefCounted
## Shared by the two guards of what a civilian's join or leave costs a frame (#345,
## `perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`). Not a test. A guard does its
## joins and leaves through `join` and `leave` from `Perf.frame_stats`'s `each`, then `judge`s the
## frames: the judged ones are each join's or leave's own and the `AFTER` after it; every other
## measured frame is a plain one, reported beside them. With the worst frames and what ran in each
## (`--verbose`), a red run shows whether only join and leave frames were slow.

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
## bakes and the worst frames among them, and check that no join or leave frame, nor the `AFTER`
## after it, is over `Perf.SMOOTH_MAX_MS`.
func judge(t: TestContext, label: String, stats: Dictionary) -> void:
	Perf.log_late_bakes(label)
	Perf.report_worst(label, stats)
	var samples: Array = stats["samples"]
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
	var plain: Array = []
	for frame in samples.size():
		if not judged.has(frame):
			plain.append(samples[frame])
	var beside := "plain frames: %d, median %.1f, p95 %.1f, max %.1f ms" % [
		plain.size(), _at(plain, 0.5), _at(plain, 0.95), _at(plain, 1.0),
	]
	GameLog.say("PERF %s %s" % [label, beside])
	for what: String in ["join", "leave"]:
		_judge_kind(t, label, what, samples, beside)


## `judge`'s report and check for the joins or the leaves (`what`).
func _judge_kind(
	t: TestContext,
	label: String,
	what: String,
	samples: Array,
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
			var ms: float = samples[frame]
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
	t.trace(label + " " + what + " max ms", worst)
	t.check(
		worst <= Perf.SMOOTH_MAX_MS,
		"%s: no %s frame nor the %d after is over %.1f ms (%d are; the worst %s; %s)"
			% [label, what, AFTER, Perf.SMOOTH_MAX_MS, over, worst_is, beside],
	)


## The value `share` of the way up `values` (0.5 the median, 1 the largest), 0 for none.
static func _at(values: Array, share: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(sorted.size() - 1, int(sorted.size() * share))]
