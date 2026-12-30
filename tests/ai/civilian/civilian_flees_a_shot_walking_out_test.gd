extends GameTest
## #270, docs/civilians.md CV12: a civilian walking out of the tower it hid in flees what it hears
## on the way.
## Re-pinned for #343: the road south of the house's block is 340 px, not 200, so block 7 and
## both places lie 140 px further south.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const BLOCK := 7
const START := Vector2(-86, 1040)
const GUNMAN := Vector2(-86, 1230)
## The quiet spell here (s), in place of the default 30.
const QUIET := 6.0


func describe() -> Dictionary:
	return {
		"name": "A shot as a civilian walks out sets it off again",
		"description": "A civilian that has stood up after the quiet spell hears a shot while "
			+ "still in the tower: it runs again.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# START and GUNMAN are coordinates in the district with straight parking lots and no
	# curbside parking: angled lots grow blocks and parked roads are wider, either of which
	# moves the tower.
	s.switch(&"worldgen.lot_angles", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.set_static(CivilianFlightTuning, &"quiet_time", QUIET)
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(0, 300))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, QUIET - 0.5)
	if not t.require(seen["hidden"], "premise: it hides"):
		return
	var tower := Flight.tower(t, BLOCK)
	t.require(tower.has_point(civ.global_position), "premise: in the tower")
	var spot := civ.global_position
	var walking := func() -> bool:
		return (civ.posture.stance() == &"stand"
				and civ.global_position.distance_to(spot) > 10.0)
	if not t.require(await t.until(walking, QUIET + 6.0), "premise: it sets out"):
		return
	t.require(tower.has_point(civ.global_position), "premise: still in the tower")
	t.require(not civ.movement.is_running(), "premise: walking")
	if not t.require(
			await Flight.shot(t, &"gunman", GUNMAN + Vector2(0, 300)) != Vector2.INF,
			"premise: the gunman fires again",
	):
		return
	var runs := func() -> bool: return civ.movement.is_running()
	t.check(await t.until(runs, 5.0), "it runs again (%s)" % civ.position)
