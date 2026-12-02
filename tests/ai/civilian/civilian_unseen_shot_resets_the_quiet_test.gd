extends GameTest
## #270, docs/civilians.md CV11 and CV12: a shot from a place that cannot see a hidden civilian
## does not move it, but starts its quiet spell afresh.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Where the civilian is put, before it is moved clear of the district's parking lots (a lot's
## fence and lamps stand in it), and the gunman.
const START_AT := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)
## How far (px) a place is kept off a lot, and the steps it is moved by.
const OFF_LOT := 30.0
const STEP := 10.0
const QUIET := 6.0
## The second shot comes this long (s) after the first.
const LATER := 4.0


func describe() -> Dictionary:
	return {
		"name": "A shot that cannot see a hidden civilian keeps it down",
		"description": "A second shot from the same unseeing place leaves a hidden civilian where "
			+ "it is, and its quiet spell is counted from that shot.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.set_static(CivilianFlightTuning, &"quiet_time", QUIET)
	s.actor(&"civ", &"civilian", START_AT)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


## `at` moved along x by steps of `way` px to the first place `OFF_LOT` clear of every lot.
func _off_lots(t: TestContext, at: Vector2, way: float) -> Vector2:
	var lots := DistrictReads.get_lots(t.world.district)
	while lots.any(
		func(lot: Dictionary) -> bool: return (lot["rect"] as Rect2).grow(OFF_LOT).has_point(at),
	):
		at.x += way * STEP
	return at


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	var start := _off_lots(t, START_AT, -1.0)
	civ.global_position = start
	await t.frames(5)
	var first := t.time
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, LATER - 0.5)
	if not t.require(seen["hidden"], "premise: it hides in time"):
		return
	await t.seconds(first + LATER - t.time)
	var at := civ.global_position
	var again: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	var second := t.time
	if not t.require(not Flight.seen_from(civ, again), "premise: the gunman cannot see it"):
		return
	await t.seconds(first + QUIET + 1.5 - t.time)
	t.check(Flight.hidden(civ), "past the first shot's quiet spell it is still down")
	t.check(civ.global_position.distance_to(at) < 6.0, "where it was")
	var up := func() -> bool: return civ.posture.stance() == &"stand"
	if t.check(await t.until(up, QUIET), "it stands up in the end"):
		t.check(t.time - second >= QUIET - 0.1, "a spell after the second shot")
