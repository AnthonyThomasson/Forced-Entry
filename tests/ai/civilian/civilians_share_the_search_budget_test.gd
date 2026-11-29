extends GameTest
## #270, docs/civilians.md CV9: the hide searches of all civilians share one budget of work a
## physics frame. Given a budget that finishes one search a frame, twenty who hear one shot set off
## a frame apart, not together.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const ROWS := 4
const COLUMNS := 5
const GUNMAN := Vector2(100, 400)


func describe() -> Dictionary:
	return {
		"name": "Twenty civilians share the search budget",
		"description": "With a budget of one search a frame, twenty civilians hearing "
			+ "one shot set off over twenty frames.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 800))
	# One unit a frame: a spot in hand still runs to its end, so one search a frame finishes.
	s.set_static(CivilianFlightTuning, &"units_per_frame", 1)
	for i in ROWS * COLUMNS:
		var at := Vector2(400 + 120 * (i % COLUMNS), 150 + 150 * int(i / float(COLUMNS)))
		s.actor(StringName("civ%d" % i), &"civilian", at)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-60, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var set_off := {}
	var look := func() -> bool:
		for i in ROWS * COLUMNS:
			var civ := t.actor(StringName("civ%d" % i))
			if not set_off.has(i) and civ.movement.is_running():
				set_off[i] = Engine.get_physics_frames()
		return set_off.size() == ROWS * COLUMNS
	if not t.require(await t.until(look, 10.0), "all twenty set off (%d did)" % set_off.size()):
		return
	var frames: Array = set_off.values()
	frames.sort()
	var span: int = frames[-1] - frames[0]
	t.check(span >= 15, "they set off over %d frames, not together" % span)
