extends GameTest
## #270, docs/civilians.md CV11: a civilian running from shooting that is then shot at from
## another side, by one who can see it, starts a flight from there: it comes no nearer the second
## shot.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(-673, 40)
## East of the civilian, and well ahead of its way west.
const FIRST := Vector2(-360, -12)
const SECOND := Vector2(-1160, 40)
## The second fires once the civilian is running (px west of its start).
const GONE := 40.0


func describe() -> Dictionary:
	return {
		"name": "A civilian turns from a shot ahead of it",
		"description": "Running west from one gunman, a civilian is shot at from the west: it "
			+ "turns, coming no nearer the second.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	# The least time a flight is held to before another side turns it: none, so the second shot
	# can come early in the run.
	s.set_static(CivilianFlightTuning, &"settle_time", 0.0)
	s.actor(&"civ", &"civilian", START)
	s.actor(&"first", &"puppet", FIRST, { "start_slot": 3 })
	s.actor(&"second", &"puppet", SECOND, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(300, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var off := func() -> bool: return civ.global_position.x < START.x - GONE
	if not t.require(await t.until(off, 5.0), "premise: it runs west (%s)" % civ.position):
		return
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(-300, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	t.require(Flight.seen_from(civ, second), "premise: the second gunman sees the civilian")
	var then := civ.global_position.distance_to(second)
	var seen: Dictionary = await Flight.until_hidden(t, civ, second, 20.0)
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	# A running body takes a few px to turn.
	t.check(
		seen["least"] >= then - 40.0,
		"it comes no nearer the second shot: %.0f px from %.0f" % [seen["least"], then],
	)
