extends GameTest
## #270, docs/civilians.md CV12: after a quiet spell with no shooting heard, a hidden civilian
## stands up and goes back to walking: out of the tower it hid in, then on sidewalks and crossings
## only, never running.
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
		"name": "A hidden civilian goes back to walking after the quiet spell",
		"description": "A civilian hidden in a tower stays down until the quiet spell is over, "
			+ "then walks out and on along the walkway.",
		"tags": ["ai", "civilian", "district", "flight", "walkway"],
		"timeout": 80.0,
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
	var heard := t.time
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, QUIET - 0.5)
	if not t.require(seen["hidden"], "premise: it hides"):
		return
	var tower := Flight.tower(t, BLOCK)
	t.require(tower.has_point(civ.global_position), "premise: in the tower")
	var up := func() -> bool: return civ.posture.stance() == &"stand"
	if not t.require(await t.until(up, QUIET + 3.0), "it stands up again"):
		return
	t.check(t.time - heard >= QUIET - 0.1, "not before the spell is over")
	await _walks_on(t, civ, tower)


## `civ` leaves `tower`, then walks on along the walkway without running.
func _walks_on(t: TestContext, civ: Node2D, tower: Rect2) -> void:
	var out := func() -> bool: return not tower.grow(10.0).has_point(civ.global_position)
	if not t.require(await t.until(out, 25.0), "it walks out of the tower (%s)" % civ.position):
		return
	var streets := DistrictReads.get_district_street(t.world.district)
	var strips := Walk.crossings(t.world.district)
	var from := civ.global_position
	var bad := { "ran": false, "off": Vector2.INF }
	var watch := func() -> bool:
		var at := civ.global_position
		bad["ran"] = bad["ran"] or civ.movement.is_running()
		if not Walk.on_foot(streets, strips, at):
			bad["off"] = at.round()
		return false
	await t.until(watch, 10.0)
	t.check(not bad["ran"], "it does not run")
	var off: Vector2 = bad["off"]
	t.check(off == Vector2.INF, "it keeps to sidewalks and crossings: off at %s" % off)
	t.check(civ.global_position.distance_to(from) > 80.0, "and walks on (%s)" % civ.position)
