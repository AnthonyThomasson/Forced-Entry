extends GameTest
## Frame-time guard for civilians joining and leaving the drawn game (#345, `docs/civilians.md`
## CV17, CV18). Windowed only, run on request: headless draws nothing, so there it is SKIPPED, and
## the hook leaves the domain out. The downtown district of the match guards with 100 civilians and
## no combatants (calm: nothing else in the frame is heavy), under Main's `View3D` as Main lights
## it, the camera still over the most of them. A civilian leaves or joins every `EVERY` frames, by
## turns: one on screen leaves and another joins exactly where it stood, drawn there; one off
## screen leaves and another joins on a drawn spot, wherever it falls. So the screen stays as full
## as it began. No join or leave frame, nor the two after it, may be over two 60 fps frames (33.4
## ms, `Perf.SMOOTH_MAX_MS`); the plain frames between are reported beside them. Every measured
## frame must have been drawn, as for `perf/render_3d_post_cost`, whose window probe this one uses.
## Run: `tools/run_tests.sh --windowed --quiet --verbose --id=perf/civilian_join_drawn`.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Churn := preload("res://tests/_perf/churn_probe.gd")
const PostProbe := preload("res://tests/perf/render_3d_post_cost_test.gd")
const ViewScript := preload("res://scenes/main_view3d.gd")
const CIVILIANS := 100
const SIZE := Vector2i(1152, 648)
## Seconds the district plays under the view before the window opens.
const SETTLE_S := 4.0
const MEASURE_FRAMES := 600
## A join or a leave every this many frames, from the frame `FIRST`.
const EVERY := 15
const FIRST := 7
## What happens, over and over: a leave and a join by turns, so the crowd stays 99 or 100.
const ROUND := [
	"leave on screen",
	"join at a point",
	"leave off screen",
	"join on a drawn spot",
]
## The least of each kind of join and leave the window must have held, and of civilians on screen
## when it opens.
const LEAST := 8
## How far (px) round a civilian the others are counted to choose where the camera looks.
const CROWDED := 450.0
## The seed the view's lights flicker by.
const LIGHT_SEED := 10

var _churn := Churn.new()
var _view: CanvasLayer
var _camera: Camera2D
## Where the last civilian to leave the screen stood: on screen and on the walkway, free again.
var _freed := Vector2.INF
## Joiners at a point whose frames are not over yet: `[frame due, joiner]`.
var _to_see: Array = []
## Joiners at a point seen drawn on screen.
var _seen := 0
## The drawn-frame count's notes (`render_3d_post_cost_test.gd`, `note_drawn`).
var _noted := { "sampled": 0, "undrawn": 0 }


func describe() -> Dictionary:
	return {
		"name": "Civilians join and leave the drawn game without a slow frame",
		"description": "A calm district with 100 civilians in the 3D view; civilians leave and "
			+ "join on screen, and no frame a join or leave touches takes over two 60 fps frames. "
			+ "Windowed only.",
		"tags": ["perf", "render", "3d", "civilian", "spawn"],
		"timeout": 90.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.district(Perf.MATCH_SEED, Perf.MATCH_PLAN)
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": CIVILIANS },
	)
	s.lock_interaction([&"camera"])


func run(t: TestContext) -> void:
	if DisplayServer.get_name() == "headless":
		t.skip(
			"NOT RUN: windowed only, headless draws no join frame "
				+ "(tools/run_tests.sh --windowed --id=perf/civilian_join_drawn)",
		)
		return
	var crowd: MatchCivilians = t.world.match_handle.crowd
	if not t.require(
			crowd.civilians.size() == CIVILIANS and t.world.match_handle.combatants.is_empty(),
			"a hundred civilians stand and no combatant (%d)" % crowd.civilians.size(),
	):
		return
	var window: GameTest = PostProbe.new()
	window._keep_on_top(t)
	var original := DisplayServer.window_get_size()
	DisplayServer.window_set_size(SIZE)
	await t.frames(10)
	var actual := Vector2i(t.world.get_tree().root.get_visible_rect().size)
	if not t.require(actual == SIZE, "the window is %s (is %s)" % [SIZE, actual]):
		return
	_show_drawn(t, crowd)
	Perf.warm_sounds()
	await t.seconds(SETTLE_S)
	var on_screen := crowd.civilians.filter(_drawn).size()
	GameLog.say("PERF drawn join: %d of %d civilians on screen" % [on_screen, CIVILIANS])
	if not t.require(on_screen >= LEAST, "premise: civilians on screen (%d)" % on_screen):
		return
	var each := func(frame: int) -> void:
		if frame == 0:
			window.start_noting()
		else:
			window.note_drawn(_noted)
		_look_at_joiners(t, frame)
		if frame % EVERY == FIRST and frame + Churn.AFTER < MEASURE_FRAMES:
			_happen(t, crowd, frame, ROUND[int(frame / float(EVERY)) % ROUND.size()])
	Perf.mark_bakes()
	var stats := await Perf.frame_stats(t, MEASURE_FRAMES, each)
	window.note_drawn(_noted)
	_check_all_drawn(t)
	t.check(window._mean_brightness(t) >= PostProbe.LIT, "the view draws the lit district")
	_check_happened(t, crowd)
	DisplayServer.window_set_size(original)
	_churn.judge(t, "drawn join", stats)


## Each measured frame was looked at and was drawn (`_noted`).
func _check_all_drawn(t: TestContext) -> void:
	t.check(
		_noted["undrawn"] == 0 and _noted["sampled"] == MEASURE_FRAMES,
		(
			"every measured frame was drawn (%d of %d not): keep the window visible and run it "
			+ "with tools/run_tests.sh, or these times cannot be judged"
		) % [_noted["undrawn"], _noted["sampled"]],
	)


## Show the world as Main draws a match, the camera still over the civilian with the most others
## about it.
func _show_drawn(t: TestContext, crowd: MatchCivilians) -> void:
	_camera = t.world.get_viewport().get_camera_2d()
	_camera.set_process(false)
	_camera.set_physics_process(false)
	_camera.zoom = Vector2.ONE
	var centre := Vector2.ZERO
	var most := 0
	for civilian: Node2D in crowd.civilians:
		var about := crowd.civilians.filter(
			func(c: Node2D) -> bool:
				return c.global_position.distance_to(civilian.global_position) < CROWDED,
		).size()
		if about > most:
			most = about
			centre = civilian.global_position
	_camera.global_position = centre
	_view = ViewScript.new()
	t.world.add_child(_view)
	_view.begin(_camera)
	_view.mirror_world(t.world)
	_view.light_world(t.world, LIGHT_SEED, WorldGen.district_rooms(t.world.district))
	t.world.visible = false


## Whether `civilian` is drawn on screen now: its mesh shows and the view's camera reaches it.
func _drawn(civilian: Node2D) -> bool:
	var mesh: Node3D = _view.carrier.mesh_of(civilian)
	return (mesh != null
			and mesh.is_visible_in_tree()
			and _view.rig.camera.is_position_in_frustum(mesh.global_position))


## The join or leave `step` (`ROUND`) in the measured frame `frame`.
func _happen(t: TestContext, crowd: MatchCivilians, frame: int, step: String) -> void:
	if step.begins_with("leave "):
		var seen := step == "leave on screen"
		var found := crowd.civilians.filter(func(c: Node2D) -> bool: return _drawn(c) == seen)
		if not t.require(not found.is_empty(), "a civilian to %s" % step):
			return
		var leaver: Node2D = found.front()
		if seen:
			_freed = leaver.global_position
		_churn.leave(crowd, frame, step.trim_prefix("leave "), leaver)
		return
	var how := step.trim_prefix("join ")
	var at := _freed if how == "at a point" else Vector2.INF
	var joiner := _churn.join(crowd, frame, how, at)
	if not t.require(joiner != null and crowd.civilians.has(joiner), "one joins %s" % how):
		return
	if how == "at a point":
		_to_see.append([frame + Churn.AFTER + 1, joiner])


## Note the joiners at a point drawn on screen once their judged frames are over (`frame`).
func _look_at_joiners(t: TestContext, frame: int) -> void:
	while not _to_see.is_empty() and frame >= _to_see[0][0]:
		var joiner: Node2D = _to_see.pop_front()[1]
		if t.check(_drawn(joiner), "%s is drawn on screen where it joined" % joiner.name):
			_seen += 1


## Joins of both kinds and leaves happened, those at a point were on screen, and the crowd shows it.
func _check_happened(t: TestContext, crowd: MatchCivilians) -> void:
	var at_points := _churn.count("join", "at a point")
	var on_spots := _churn.count("join", "on a drawn spot")
	var seen_leaves := _churn.count("leave", "on screen")
	var unseen_leaves := _churn.count("leave", "off screen")
	t.check(at_points >= LEAST, "premise: joins at a point (%d)" % at_points)
	t.check(on_spots >= LEAST, "premise: joins on a drawn spot (%d)" % on_spots)
	t.check(seen_leaves >= LEAST, "premise: leaves on screen (%d)" % seen_leaves)
	t.check(unseen_leaves >= LEAST, "premise: leaves off screen (%d)" % unseen_leaves)
	t.expect_eq(_seen, at_points, "premise: every join at a point was seen on screen")
	t.expect_eq(
		crowd.civilians.size(), CIVILIANS + at_points + on_spots - seen_leaves - unseen_leaves,
		"premise: the crowd's count",
	)
