extends GameTest
## #270, docs/civilians.md CV12: one civilian with no way out of a building does not keep the
## others from theirs. One stands in a pocket of a tower the map seals, with no way it went in to
## go back by; another in the same tower, spawned after it, still walks out.
## Re-pinned for #343: the roads between the house and block 8 are 340 px, not 200, so block 8
## and its places lie 140 px further east and south.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const SEED := 23
const BLOCK := 8
const DOOR := Vector2(1724, 880)
## Behind the open leaf, and clear of it, in the same tower.
const SEALED := Vector2(1698, 950)
const FREE := Vector2(1688, 865)


func describe() -> Dictionary:
	return {
		"name": "A civilian with no way out does not hold up another's",
		"description": "Of two civilians in a tower, one sealed in a pocket, the other walks out.",
		"tags": ["ai", "civilian", "district", "door", "navigation"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, Walk.PLAN)
	# SEALED, FREE and DOOR are coordinates in the district with straight parking lots and no
	# curbside parking: angled lots grow blocks and parked roads are wider, either of which
	# moves the tower.
	s.switch(&"worldgen.lot_angles", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.actor(&"stuck", &"civilian", SEALED)
	s.actor(&"free", &"civilian", FREE)


func run(t: TestContext) -> void:
	var stuck := t.actor(&"stuck") as Node2D
	var free := t.actor(&"free") as Node2D
	# Both held where they are until the map has taken the open door in.
	for civ: Node2D in [stuck, free]:
		civ.set_physics_process(false)
	var door := Flight.door_at(t, DOOR)
	if not t.require(door != null, "premise: the tower's door"):
		return
	door.open_fully(null)
	var map := NavWorld.map_of(stuck)
	var out := Vector2(1780, 950)
	var sealed := func() -> bool:
		var way := NavBuilder.route(map, SEALED, out)
		return way[way.size() - 1].distance_to(out) > 40.0
	if not t.require(await t.until(sealed, 8.0), "premise: the open leaf seals the pocket"):
		return
	var tower := Flight.tower(t, BLOCK)
	t.require(tower.has_point(free.global_position), "premise: the other is indoors")
	for civ: Node2D in [stuck, free]:
		civ.set_physics_process(true)
	var left := func() -> bool: return not tower.has_point(free.global_position)
	t.check(await t.until(left, 15.0), "the other walks out (at %s)" % free.global_position.round())
	t.check(tower.has_point(stuck.global_position), "premise: the sealed one is still in")
