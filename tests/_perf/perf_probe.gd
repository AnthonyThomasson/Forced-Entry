extends RefCounted
## Shared helper for the performance tests (domain `perf`, tests/perf/). Load it with
## `const Perf := preload("res://tests/_perf/perf_probe.gd")`. Not a test (no `_test.gd` suffix).
##
## A frame's cost is the wall time of the main-loop iteration it ran in (`frame_stats`): headless
## runs use `--fixed-fps 60`, which outruns the wall clock, so that is the wall time between two
## physics frames, the real CPU cost of a frame. Budgets are wall-clock limits: the `SMOOTH_*`
## standard below for a frame loop, or (for one-shot work) a multiple of the baseline stated in the
## test.
##
## Beside the ms, on a Mac, `frame_stats` samples the instructions the main thread retired in each
## frame (`instruction_counter.gd`, `frame_points.gd`). Where they are counted, a frame check is
## judged on them, against its ceiling (`instruction_ceilings.gd`), and on the ms only in a quiet
## run (`within_frame`, perf-instructions.md).

const Instructions := preload("res://tests/_perf/instruction_counter.gd")
const Points := preload("res://tests/_perf/frame_points.gd")
const Fingerprint := preload("res://tests/_perf/fight_fingerprint.gd")
const Report := preload("res://tests/_perf/frame_report.gd")
const Ceilings := preload("res://tests/_perf/instruction_ceilings.gd")
## Set by tools/run_tests.sh for a process whose `--quiet` gate got a quiet machine.
const QUIET_VAR := "FE_PERF_QUIET"
## The standard a running match must meet, for every frame-based stress test: the average frame fits
## in one 60 fps frame (16.7 ms, the Performance overlay's target), the 95th percentile stays near
## it, and no frame takes over two.
const SMOOTH_AVG_MS := 16.7
const SMOOTH_P95_MS := 20.0
const SMOOTH_MAX_MS := 33.4
## The match the match guards measure (`perf/match_5v5_stress`, `perf/match_10v10_stress`,
## `perf/grenade_match_stress`, `perf/ambush_order_stress`, and `perf/match_civilians_stress` with
## civilians added, through `configure_match`): a generated
## downtown district of seed `MATCH_SEED` (the nine towers, the streets and the ring of shells,
## built as Main builds one), its centre tower the house the fight is over, a plan pinned there:
## the largest by floor area, `MATCH_PLAN` (garage_home: five rooms, 760k px²). The plan is pinned
## rather than drawn from the seed: the match is measured in a full-size house whatever the
## catalogue holds, and a plan added or dropped changes no seed's load. A small flat would put both
## sides in each other's sight from the start, which is a different load. The district is the load
## the game plays in: a navigation map about seven times a house's polygons, a few hundred solid
## furniture footprints and a defender's house that is one of nine.
## The seed is 23: a seed plays one fixed fight, the same on every run
## (perf-determinism-causes.md). The rule that picked it is in the last of the dated notes below,
## just above `MATCH_SEED`; the earlier ones were measured on the seeds before it.
## Re-pick tried on the real-height fragments and escape judgments (#194, 2026-11-18), seeds 1 to 28
## (1 to 5 runs each, the five match guards and `perf/ambush_order_stress`): none holds them all and
## their replays, so the seed stayed 2 then. Seed 5 holds the four match guards (5v5 4.8 / 6.7,
## grenade 6.1 / 10.7, 10v10 11.0 / 17.5 to 18.4, viewed NPC 13.0 to 13.3 / 17.9 to 18.9 ms avg /
## p95, three runs, no late bake) but meets at 0.78 s in the opening: its window is 348 frames,
## under the 360 `perf/match_10v10_opening_replay` asks, and the opening guard's max is 40 to 42 ms.
## The seeds that meet at once (1, 9, 12, 14, 16, 18, 20, 22 to 28) fail the same way or on p95; 17
## holds four guards and the opening but the viewed invader dies; 19 holds four but a late bake is a
## 65 to 68 ms frame in the opening and the ambush guard; 3, 13, 15, 21 have late bakes or meet
## late.
## Accepted drift (#194, 2026-11-18): `perf/grenade_match_stress` reads +5.5% and +5.9% of the
## base's average (42a14e18, two A/B runs, different fights) over its 5% bar. Changing
## either fragment number (damage, flatness: tried 7.5/12, 12/6, 7.5/6, 12/12) re-rolls the fight
## that guard plays (27 blast hits at the base, 21 now) and costs about 0.5 ms a frame in it,
## whatever the numbers, while a single frag and stun burst is cheaper than the base's
## (`perf/grenade_burst_stress` 2.7 against 2.9 ms avg, max 12 against 15): the guard reads the
## fight it plays, not the code.
## Accepted drift (#194, 2026-11-19): furniture is a free 3D body led through Jolt, with a
## frozen 2D footprint twin (D13), and the 10v10 guards play another fight from frame 59: `perf/
## match_10v10_stress` first contact at 12.9 s (6.0 s at the base) with 21 shots in its window (4),
## avg 16.1 to 17.0 ms (11.1 to 11.7 at the base), p95 20.7 to 22.3 (14 to 16), max 95 to 104 (20);
## `match_10v10_opening` p95 18.6 to 22.4, max 37 to 39; `match_npc_vision` fails its premise
## (the viewed invader lives: it did at the base, too). Attributed, not tuned: the twin bookkeeping
## itself (`TwinSpace.update` over 706 rows) is 0.2 ms a frame, the engine step with Jolt and the
## 2D space 1 to 3 ms, and 0 to 3 of 168 free pieces are awake in the window. The 95 to 104 ms
## frame is one cold ambush ranking (`EntryPosts._ambush_ranking`, 76 ms; 18 ms at 761) the first
## time an NPC is ordered to ambush a door in the window (nav ready, a cache miss), and the two are
## two doors (`door_-490_760`, `door_-500_360`: not the same work). The pieces do not make a ray
## dearer: 4000 random rays over the district (3563 hits) cost 1.7 to 2.0 us each with the 168
## pieces free `PieceBody`s in Jolt's tree and 1.7 to 2.0 us with them `StaticBody3D`s (the house
## alone, 8 pieces: 1.2 against 1.2 us). The fight, not the pieces. No surviving 2D consumer showed
## as the cost (nav bakes 86 of 86 in time against 70 at the base). The twin bookkeeping and the 2D
## footprint go with the 2D space; the budgets are left to the performance work.
## A/B (`tools/perf_ab.sh eb62a885 09478516 --different-fights`): `match_5v5_stress` +2.5%,
## `grenade_match_stress` -12.3%, `match_10v10_opening` -2.5%, `match_npc_vision` -21.9%,
## `match_10v10_stress` +54.7% (avg; the fight above).
## Accepted drift (#194, 2026-11-21): the houses and the district tower rooms are built with
## small items on their flat tops and boxes and crates stacked on a storage floor (`RoomItems`,
## `docs/stacked-items.md` SI9: the district of seed 2 holds 785 twin bodies, 729 before, 56 of them
## `ItemBody`; Jolt's cap is 10240). The items change the fights (a bullet meets a plate, a monitor,
## a box stack; an item goes only on what is as big as it, the review's M1 fix, which moved the
## stacks again): `tools/perf_ab.sh f25eef47 9cfd891c --different-fights`, 6 rounds, medians avg /
## p95 / max in ms): `match_5v5_stress` 7.86 / 12.73 / 29.16 to 7.69 / 12.84 / 21.85,
## `grenade_match_stress` 8.32 / 14.26 / 24.67 to 7.01 / 12.58 / 30.13, `match_10v10_stress`
## 10.34 / 15.57 / 22.30 to 13.82 / 19.17 / 23.93 (+33.8% avg: the fight differs from frame 47 and
## it is another one; the first A/B before the fix read +32%; single runs read p95 20.2 to 29, over
## its 20 ms), `match_npc_vision` 13.14 / 18.63 / 23.34 to 11.40 / 16.69 / 34.00 (the max is the
## opening frame: a decision, a cone start, three callouts; its premise, the viewed invader
## living, fails at the base too). Two more guards miss their budgets with the items, and are left
## so (two runs each, a quiet machine): `match_10v10_opening` p95 21.8 and 22.4 ms (20.2 and 20.8 at
## the base, over its 20 already), `match_npc_vision` max 34.6 ms over its 33.4 (and the premise).
## Not tuned, no standard loosened: the items moved the fight and the seed pick was left open (the
## 10v10 guards over at least 24 seeds a side on a quiet machine, the `match_npc_vision` premise
## and seed).
## Accepted drift (#194, 2026-11-21): the shelves and the stock give up what they built
## in (`docs/stacked-items.md` SI13: books in runs of up to six, shelf boxes, shoes, two or three
## loose crates a stack, a pallet with four wrapped boxes, the hotplate's plate and pan are items;
## the crate stacks and pallets are non-solid places, and the stockroom's floor is strewn with
## stacks of boxes and crates around them again).
## Twin bodies, counted one way: `TwinSpace.bodies()` 120 frames after `s.district(MATCH_SEED,
## "garage_home")` is built (the bodies that have a twin; the plan is named with every count, since
## another plan is another count): seed 2 holds 881 and seed 13 1031 at eaf06c4f, and
## 1165 and 1410 with the shops' items (the shop, noodle, clinic and ripperdoc pieces
## carry what they drew, `docs/stacked-items.md` SI16), against Jolt's 10240. The figures given
## earlier (865 and 984, then 731 and 895) were counted another way or not reproduced.
##
## Absolute standards (`tools/run_tests.sh --domain=perf`, `--base=08f43a10` and the tip,
## the failing ones again alone, one after the other, load 6 to 13 from other workers: a loaded
## run fails nearly every guard at either revision): at the tip every guard passes alone but
## `perf/match_npc_vision`; the five that failed in the loaded run (`nav_plan_ring_stress`,
## `nav_snap_repeat_stress`, `npc_crowd_stress`, `shot_layer_cost`, `vehicle_fleet_stress`) pass
## alone at both revisions, as do the four match guards at the tip (the base's own 10v10 p95 read
## 23.4 and 20.6 in that run). `match_npc_vision` fails at both: at the base its premise (the
## viewed invader lives) and a 35.8 max, at the tip the invader lives the whole window (the fight
## moved) and the window reads avg 18.4 / p95 27.9 / max 34.0 over 16.7 / 20 / 33.4. Not tuned, no
## standard loosened: the seed and premise were left to the re-pick below.
## Red at the tip, left to the re-pick below (#194, 2026-11-21; measured at e9156c56, before the
## shelves' items merge: not again after it, the home tops add 7 bodies to a 691-body district;
## `match_10v10_stress` max 39 against its 33.4 budget, passed at the base; not accepted, not
## tuned): the painted props of the desk,
## side table, console, nightstand, dresser, counters, island and workbench are items now
## (`RoomItems.carry`, SI13), and those tops take no random fill; the district of seed 2 holds 782
## bodies (775 at 08f43a10, 63 `ItemBody` against 56; seed 35, the most of ten tried, 818 against
## 817; Jolt's cap is 10240) and every item is asleep within 4 s. Two runs a side at 08f43a10 and
## e9156c56 (load 4 to 5, not quiet): `match_10v10_stress` max 27.3 and under 33.4 at the base, 39.2
## and 39.8 at the tip (avg 13.8 and 14.2, p95 18.6 and 19.0: inside), `match_10v10_opening` max
## 30.0 and 31.1 against 42.6 and 39.8 (it misses its avg and p95 at the base already),
## `match_npc_vision` red at both (the premise, the viewed invader living). The fight is another
## one, not a dearer one: the first frame it differs on is 65 (an NPC 1 px off), contact comes at
## 14.6 s against 6.0 s, 72 decisions asked against 60, and its worst frames hold the same work as
## the base's (a decision with a grenade build, a shot's sounds). The items' own cost is nil: over a
## fixed 6 s warm-up and 300 frames in that district (no wait for contact), avg / p95 / max in ms
## read 14.4 to 15.0 / 19.6 to 20.7 / 23.3 to 31.0 at the base and 10.7 to 11.3 / 12.8 to 13.7 /
## 15.2 to 22.3 at the tip, with at most 3 rigid bodies awake after it at the base and none at the
## tip. Not tuned, no budget loosened: the 10v10 seeds (at least 24 a side) and the
## `match_npc_vision` premise were left to the re-pick below.
## #194 re-pick (2026-11-24, was 2): at the 3D tip the first contact comes in the match's
## first second (a sighting through a window over real heights; seed 2 contacted at 7.1 s before
## the 3D world, 3.1 s with it). Over seeds 1 to 32 (one play each, load 3 to 6, alone, at
## b3ca278b) the first contact reads 0 to 0.5 s on 15 seeds, 0.5 to 1 s on 7, 1 to
## 3 s on 3, 3 to 6 s on 3, 6 to 10 s on 3 and 17 s on one: the median is 0.525 s. The rule that
## picks the seed: the contact time nearest that median, the viewed invader living through the
## `match_npc_vision` window, the contact inside the opening window: seed 23 (contact 0.50 s).
## Seed 2 is a 7.1 s outlier of the 3D fight and its viewed invader dies in the window. Not a pick
## by passing (opening passes on 2 of 32 seeds, stress 5, vision 0): the guards' budgets stand.
const MATCH_SEED := 23
const MATCH_PLAN := "garage_home"
## Test seconds a match guard's warm-up runs before it waits for contact (`warm_until_contact`).
const MATCH_WARMUP_S := 6.0
## The most (s) the warm-up runs on past `MATCH_WARMUP_S` for the sides to make contact (a shot
## fired, and some NPC knowing a hostile). The match has no doors (`configure_match`): with them
## on, some runs saw no contact within the window (#178, #159). The invaders start in the street
## outside the front door and the 5v5 fight took 18 to 26 s of test time to start over a dozen runs
## in the district (a house: 21 s), so the window is a half again as long.
const MATCH_CONTACT_WITHIN := 30.0
## Frames of a match's opening the opening guard (`perf/match_10v10_opening`) measures from the
## first contact: five seconds at 60 fps, the first sighting, the first decisions and the first
## shots, the first grenade throws and the first escape searches (`perf-opening.md`).
const OPENING_FRAMES := 300
## How many frames the worst-frames report names (`within_frames`).
const WORST_FRAMES := 5
## The engine lines a match guard allows (`allowed_logs`): a real match re-bakes the navmesh while
## furniture is shoved around, and now and then the bake of overlapping footprints is rejected by
## the engine (about one run in five). That is a nav bug no guard is about; the bake's cost is part
## of what each measures, so the lines are allowed rather than the re-bake switched off.
const MATCH_LOGS := [
	"Navigation map synchronization error",
	"NavigationPolygon polygon convex partition failed",
]

## `NavBake`'s started and late counts and `NavGather`'s late fusings when the running guard's
## warm-up began (`log_late_bakes`): empty until `warm_until_contact` takes one, and again once
## `log_late_bakes` has read it.
static var _bakes_mark: Array = []
## The instruction ceilings the frame checks are held to (`instruction_ceilings.gd`). A harness
## probe puts its own here through the `StaticLedger`.
static var ceilings: Dictionary = Ceilings.MILLIONS


## Declare a match guard's match in `s`: the downtown district `MATCH_SEED` with `MATCH_PLAN` as
## its centre house (the match is fought over that house, in nine towers and their streets),
## `per_side` defenders and as many invaders built as Main builds a match (`s.declared_match`),
## scripted Von (combat, engage) and the callouts, vision and pursuit on. `civilians` more stand on
## the district's sidewalks (a test world has none unless asked; Main builds 100).
static func configure_match(s: TestSetup, per_side: int, civilians := 0) -> void:
	s.district(MATCH_SEED, MATCH_PLAN)
	# Doors off until #178 and #159 make this family door-aware.
	s.switch(&"worldgen.doors", false)
	s.von_script([{ "pick": "combat" }, { "pick": "engage" }])
	s.switch(&"ai.callouts", true)
	s.switch(&"ai.vision", true)
	s.switch(&"ai.pursuit", true)
	s.declared_match({
		"defenders": { "count": per_side },
		"invaders": { "count": per_side },
		"civilians": civilians,
	})


## Record the fight's fingerprint (`fight_fingerprint.gd`, perf-fingerprint.md) from now to the end
## of the test: every NPC of `npcs` (spawn order) each physics frame, the warm-up and the whole
## window. A match guard calls it first thing in `run`, passing itself as `test`. Does nothing, and
## costs nothing, unless the environment's `GAME_TEST_FINGERPRINT_DIR` is set.
static func record_fight(t: TestContext, test: GameTest, npcs: Array) -> void:
	Fingerprint.begin(t, Fingerprint.test_id_of(test), npcs)


## A match guard's warm-up: `MATCH_WARMUP_S` s, then on until its sides are in contact
## (`await_contact` over `characters`, at most `MATCH_CONTACT_WITHIN` s more), `require`d as the
## guard's premise. Returns whether it held (false: the test has ended).
static func warm_until_contact(t: TestContext, label: String, characters: Array) -> bool:
	mark_bakes()
	await t.seconds(MATCH_WARMUP_S)
	return t.require(
		await await_contact(t, label, characters, MATCH_CONTACT_WITHIN),
		("premise: the fight is on within %.0f s of the warm-up, a shot fired and some NPC "
				+ "knowing a hostile (%.1f s)")
			% [MATCH_CONTACT_WITHIN, t.time],
	)


## Take the nav bakes' counts now, for `log_late_bakes` (a guard whose window opens by itself, not
## through `warm_until_contact`, marks where it opens).
static func mark_bakes() -> void:
	_set_bakes_mark([NavBake.started_total, NavBake.late_total, NavGather.late_total])


## Set `_bakes_mark` through the `StaticLedger`.
static func _set_bakes_mark(mark: Array) -> void:
	StaticLedger.override(load("res://tests/_perf/perf_probe.gd"), &"_bakes_mark", mark)


## Wait for the fight's first sign: a shot fired or some NPC among `characters` knowing a hostile,
## whichever comes first, at most `limit_s` s of test time (the guard of a match's opening opens its
## window there, `perf-opening.md`). Logs when it came (`PERF <label> first contact at <s> s`).
## Returns what it was, `"shot"` or `"sighting"`, or `""` when none came; the caller `require`s it.
static func await_first_contact(
	t: TestContext, label: String, characters: Array, limit_s: float,
) -> String:
	var cause := [""]
	var on := func() -> bool:
		if t.happened(&"shot"):
			cause[0] = "shot"
		elif characters.any(func(c): return knows_hostile(c)):
			cause[0] = "sighting"
		return cause[0] != ""
	if not await t.until(on, limit_s):
		return ""
	GameLog.say("PERF %s first contact at %.2f s (a %s)" % [label, t.time, cause[0]])
	return cause[0]


## Run a match guard's warm-up on until its sides are in contact: a shot has been fired and some
## NPC among `characters` knows a hostile (`knows_hostile`) at once, at most `limit_s` s of test
## time more. Logs when contact came (`PERF <label> contact at <s> s`). Returns whether it came; the
## caller `require`s it as its premise.
static func await_contact(t: TestContext, label: String, characters: Array, limit_s: float) -> bool:
	var on := func() -> bool:
		return t.happened(&"shot") and characters.any(func(c): return knows_hostile(c))
	if not await t.until(on, limit_s):
		return false
	GameLog.say("PERF %s contact at %.1f s" % [label, t.time])
	return true


## Whether character `c` (an NPC) knows a hostile now (`known_contacts_for_display()`, interface 7);
## false for a dead or freed one and for a character with no AI controller.
static func knows_hostile(c: Node) -> bool:
	if not is_instance_valid(c) or ("health" in c and c.health.is_dead):
		return false
	var brain := TestContext.controller_of(c, &"known_contacts_for_display")
	if brain == null:
		return false
	return brain.known_contacts_for_display().any(func(k): return k.get("hostile", false))


## Render every sound the way the game's background pre-warm has by the time a match is fought.
## Headless runs skip that pre-warm, so a test that plays sound would otherwise pay each variant's
## first synthesis (9 to 35 ms) mid-measurement.
static func warm_sounds() -> void:
	for pair: Array in Sound.library():
		SoundBank.sound(pair[0], pair[1])


## Wall-clock milliseconds one synchronous `work.call()` takes.
static func time_ms(work: Callable) -> float:
	var start := Time.get_ticks_usec()
	work.call()
	return (Time.get_ticks_usec() - start) / 1000.0


## Wall-clock cost of `frames` physics frames of the running test: `{ avg_ms, p95_ms, max_ms,
## samples, ran, instructions }`: the ms of each frame; `instructions`, the main thread's between
## the same two points (`{ state, reason, avg, p95, max, samples }`, `instruction_counter.gd`'s
## state; a counter that is broken FAILs the test here, naming why); and `ran`, what ran in each
## (`frame_report.gd`, `report_worst`): an empty Array unless the game's log is on (`--verbose`;
## nothing is counted otherwise).
## `each`, if valid, is called with the frame index at the start of every measured frame (to keep
## applying load). A frame costs the main-loop iteration it ran in. Under `--fixed-fps`
## (tools/run_tests.sh) every iteration steps physics once and the next one follows at once, so
## that is the wall time from one physics frame to the next. A run paced to the clock (the editor's
## GdUnit panel, which gdUnit starts without `--fixed-fps`) also runs iterations that step no
## physics while it waits for the next step: a frame followed by one ends where that iteration's
## process frame begins, so a budget measures the work and not the 60 Hz pace.
static func frame_stats(t: TestContext, frames: int, each := Callable()) -> Dictionary:
	var tree := t.world.get_tree()
	var points := Points.new()
	_fail_if_broken(t, points.counter)
	var stop := func() -> void:
		if tree.process_frame.is_connected(points.mark):
			tree.process_frame.disconnect(points.mark)
	tree.process_frame.connect(points.mark)
	t.world.tree_exiting.connect(stop)  # a test that ends mid-measurement
	var counters: RefCounted = Report.counters_of(t) if GameLog.enabled else null
	await t.frames(1)
	points.begin()
	for i in frames:
		if each.is_valid():
			each.call(i)
		if counters != null:
			counters.sample()
		await t.frames(1)
		points.end_frame()
	stop.call()
	if counters != null:
		counters.sample()
	_fail_if_broken(t, points.counter)
	return _stats_of(points.ms).merged({
		"samples": points.ms,
		"ran": counters.ran_per_frame() if counters != null else [],
		"instructions": _summary(points.instructions).merged({
			"state": points.counter.state,
			"reason": points.counter.reason,
			"samples": points.instructions,
		}),
	})


## FAIL the test if `counter` is broken. Said as soon as it is known (a library the engine cannot
## open also logs an error, which ends the test a physics frame later), and once a test, however
## many windows it measures: the test's own checks say whether it was.
static func _fail_if_broken(t: TestContext, counter: Instructions) -> void:
	const SAID := "the instruction counter is broken: "
	var told := func(c: Dictionary) -> bool: return c["message"].begins_with(SAID)
	if counter.broken() and not t.verdict.checks.any(told):
		t.check(false, SAID + counter.reason)


## Live nodes in the whole scene tree (and detached trees), for leak checks.
static func nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


## Record `value` as the measurement `label` (printed as `PERF label value`, traced, kept in the
## failure bundle) and check it stays within `limit`. Returns whether it did.
static func within(t: TestContext, label: String, value: float, limit: float) -> bool:
	GameLog.say("PERF %s %.2f (budget %.2f)" % [label, value, limit])
	t.trace(label, value)
	return t.check(value <= limit, "%s: %.2f is over its budget of %.2f" % [label, value, limit])


## Log (`PERF <label> nav bakes late N of M, gather fusings late K`) how many of the nav bakes
## started since the guard's `warm_until_contact` were still running when their landing frame came
## (`NavBake`: a late one holds the frame), so a creeping share shows in the log before it shows in
## a frame budget. Logs nothing for a test that took no mark (it never ran `warm_until_contact`: not
## a match guard), and reads the mark once, so one guard's mark never reaches the next test.
static func log_late_bakes(label: String) -> void:
	if _bakes_mark.is_empty():
		return
	var mark := _bakes_mark
	_set_bakes_mark([])
	GameLog.say("PERF %s nav bakes late %d of %d, gather fusings late %d" % [
		label,
		NavBake.late_total - mark[1],
		NavBake.started_total - mark[0],
		NavGather.late_total - mark[2],
	])


## `within_frame` for each of a `frame_stats` result's average, 95th percentile and worst frame,
## against the frame standard every frame-based test holds: `SMOOTH_AVG_MS`, `SMOOTH_P95_MS`,
## `SMOOTH_MAX_MS`. A guard whose p95 or worst frame has its own decided budget passes it as
## `p95_limit` or `max_limit`; the average and whichever of the two it does not pass keep the
## standard.
static func within_frames(
	t: TestContext,
	label: String,
	stats: Dictionary,
	p95_limit := SMOOTH_P95_MS,
	max_limit := SMOOTH_MAX_MS,
) -> void:
	log_late_bakes(label)
	report_worst(label, stats)
	within_frame(t, label, "avg", stats, SMOOTH_AVG_MS)
	within_frame(t, label, "p95", stats, p95_limit)
	within_frame(t, label, "max", stats, max_limit)
	report_uncounted(t, label, stats)


## Judge one figure (`metric`: `avg`, `p95` or `max`) of a headless frame loop against its ms
## `budget` and the instruction ceiling recorded for `label` and `metric`. This is the one place
## that says which of the two is judged (perf-instructions.md): where `stats` holds a working
## counter's instructions, those, and the ms only in a run the wrapper's quiet gate let through
## (`QUIET_VAR`); where it does not, the ms. A premise or a count a guard checks itself is judged
## either way. `stats` is a `frame_stats` result, or holds the same two entries for the metric
## (`<metric>_ms` and `instructions`), with `over` naming what a difference is over. A `detail` ends
## a failure's message: the ms failure's in `stats`, the instruction failure's in `instructions`.
static func within_frame(
	t: TestContext,
	label: String,
	metric: String,
	stats: Dictionary,
	budget: float,
) -> void:
	var counting := _counting(stats)
	var ms_judged := not counting or OS.get_environment(QUIET_VAR) != ""
	var over: String = stats.get("over", "")
	var ms: float = stats[metric + "_ms"]
	var line := "%s %s ms/frame%s" % [label, metric, over]
	GameLog.say("PERF %s %.2f (budget %.2f%s)" % [
		line, ms, budget, "" if ms_judged else ", not judged",
	])
	t.trace(line, ms)
	if ms_judged:
		t.check(ms <= budget, "%s: %.2f is over its budget of %.2f%s" % [
			line, ms, budget, stats.get("detail", ""),
		])
	if not counting:
		return
	var millions: float = stats["instructions"][metric] / 1e6
	line = "%s %s main-thread instructions/frame%s" % [label, metric, over]
	var recorded: Dictionary = ceilings.get(label + over, {})
	var named := "ceiling %d M" % recorded[metric] if recorded.has(metric) else "no ceiling"
	GameLog.say("PERF %s %.3f M (%s)" % [line, millions, named])
	t.trace(line + " M", millions)
	if not recorded.has(metric):
		t.check(false, "no instruction ceiling is recorded for %s %s (%s): %.3f M unjudged" % [
			label + over, metric, "tests/_perf/instruction_ceilings.gd", millions,
		])
		return
	t.check(millions <= recorded[metric], "%s: %.3f M is over its ceiling of %d M%s" % [
		line, millions, recorded[metric], stats["instructions"].get("detail", ""),
	])


## Whether `stats` holds the instructions of a working counter.
static func _counting(stats: Dictionary) -> bool:
	var counted: Dictionary = stats.get("instructions", {})
	return counted.get("state", Instructions.State.NO_COUNTS) == Instructions.State.WORKING


## Where `stats` has no counts to judge, say why (`report_instructions`'s `no counts` line).
static func report_uncounted(t: TestContext, label: String, stats: Dictionary) -> void:
	if not _counting(stats):
		report_instructions(t, label, stats)


## Print and trace the main thread's instructions per frame of a `frame_stats` result that no
## check judges: `PERF <label> <avg|p95|max> main-thread instructions/frame <n> M (no budget)`, or
## one `no counts (<reason>)` line where nothing is counted (off the Mac, windowed, a run handed no
## counter, or frame times `frame_stats` did not sample). A broken counter already failed the test
## in `frame_stats`, and prints nothing here. A checked figure's line is `within_frame`'s.
static func report_instructions(t: TestContext, label: String, stats: Dictionary) -> void:
	var counted: Dictionary = stats.get("instructions", {})
	var state: int = counted.get("state", Instructions.State.NO_COUNTS)
	if state == Instructions.State.WORKING:
		for metric: String in ["avg", "p95", "max"]:
			var millions: float = counted[metric] / 1e6
			var line := "%s %s main-thread instructions/frame" % [label, metric]
			GameLog.say("PERF %s %.3f M (no budget)" % [line, millions])
			t.trace(line + " M", millions)
	elif state == Instructions.State.NO_COUNTS:
		var why: String = counted.get("reason", Instructions.why_none())
		GameLog.say("PERF %s main-thread instructions/frame: no counts (%s)" % [
			label, why if why != "" else "these frames were not sampled by the counter",
		])


## Print (`PERF <label> worst frames:` and a line each) the `WORST_FRAMES` slowest frames of a
## `frame_stats` result, each with what ran in it (`frame_report.gd`: decisions claimed and asked,
## shots, cone starts and publishes, nav bakes), so a red run names its spike. Nothing without
## `--verbose`.
static func report_worst(label: String, stats: Dictionary) -> void:
	if not GameLog.enabled or not stats.has("samples"):
		return
	GameLog.say("PERF %s worst frames:" % label)
	for entry in Report.worst(stats["samples"], stats.get("ran", []), WORST_FRAMES):
		GameLog.say("PERF %s   %s" % [label, Report.line(entry)])


## The `{ avg_ms, p95_ms, max_ms }` of the frame times `samples` (ms), zeros for none.
static func _stats_of(samples: Array[float]) -> Dictionary:
	var summary := _summary(samples)
	return { "avg_ms": summary["avg"], "p95_ms": summary["p95"], "max_ms": summary["max"] }


## The `{ avg, p95, max }` of one value a frame, zeros for none.
static func _summary(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return { "avg": 0.0, "p95": 0.0, "max": 0.0 }
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for s in samples:
		total += s
	return {
		"avg": total / samples.size(),
		"p95": sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))],
		"max": sorted[sorted.size() - 1],
	}
