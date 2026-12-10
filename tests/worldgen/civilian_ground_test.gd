extends GameTest
## #316, interface 1: the ground a site's civilians walk and flee over (`CivilianGround.of`), read
## for a district, a lone house, a hand-built site and no site, against the published reads of what
## was generated. The footprints and the margin are the test's own, so what counts of them shows.

const District := preload("res://tests/_worldgen/district_probe.gd")
const ArenaBuilder := preload("res://scenes/testing/arena_builder.gd")
const SEED := 2
const HOUSE_SEED := 7
const HOUSE_PLAN := "garage_home"
## A footprint well off every tower, and a margin that is not Navigation's.
const IN_THE_STREET := Rect2(-9000, -9000, 20, 10)
const MARGIN := 11.0
const ARENA := Rect2(50, 60, 600, 400)


func describe() -> Dictionary:
	return {
		"name": "A site's civilian ground reads what was generated",
		"description": "The ground of a district holds its walkways, towers, lots, solids and "
			+ "rooms; a lone house or arena only its rect; no site nothing.",
		"tags": ["worldgen", "district", "civilian", "walkway"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	_check_district(t)
	var house := WorldGen.generate(HOUSE_SEED, HOUSE_PLAN, Vector2(600, 800), t.world)
	var box := WorldGen.bounds(WorldGen.get_rooms(house))
	_check_bare(t, "a lone house", CivilianGround.of(house, _footprints(box), MARGIN), box)
	var arena := ArenaBuilder.build({ "rect": ARENA }, t.world)
	_check_bare(t, "an arena", CivilianGround.of(arena, _footprints(ARENA), MARGIN), ARENA)
	_check_bare(t, "no site", CivilianGround.of(null, [], MARGIN), Rect2())


func _check_district(t: TestContext) -> void:
	var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
	var towers := DistrictReads.get_towers(district)
	var lots := DistrictReads.get_lots(district)
	var graph := DistrictWalkways.of(district)
	if not t.require(
		towers.size() == 9 and not lots.is_empty() and not graph["nodes"].is_empty(),
		"premise: towers, lots and walkways",
	):
		return
	var house: Rect2 = towers[4]["rect"]
	var ground := CivilianGround.of(district, _footprints(house), MARGIN)
	t.check(ground.nodes == graph["nodes"], "the walkway's nodes")
	t.check(ground.neighbours == graph["neighbours"], "its neighbours")
	t.check(ground.blocks == graph["blocks"], "its blocks")
	t.check(
		ground.buildings == towers.map(_rect_of),
		"a building per tower: %s" % [ground.buildings],
	)
	t.check(ground.lots == lots.map(_rect_of), "a rect per lot: %s" % [ground.lots])
	# The footprint in the house is no street's solid; every tower's wall is, grown by the margin.
	var solids: Array = [IN_THE_STREET]
	for tower: Dictionary in towers:
		solids.append((tower["rect"] as Rect2).grow(tower["wall"] * 0.5 + MARGIN))
	t.check(ground.solids == solids, "the solids: %s" % [ground.solids])
	# A neighbour tower's rooms are keyed `<block>:<key>`, the house's plain.
	var others := WorldGen.district_rooms(district).filter(
		func(room: Dictionary) -> bool: return String(room["key"]).contains(":"),
	).map(_rect_of)
	t.check(
		ground.rooms.size() == others.size()
		and others.all(func(room: Rect2) -> bool: return ground.rooms.has(room)),
		"the rooms of every tower but the house (%d of %d)" % [ground.rooms.size(), others.size()],
	)
	t.check(ground.house == house, "the house is the centre tower: %s" % ground.house)
	t.check(ground.bounds == WorldGen.district_bounds(district), "bounds %s" % ground.bounds)


## A site with no streets has nothing but the house's rect.
func _check_bare(t: TestContext, label: String, ground: CivilianGround, house: Rect2) -> void:
	t.check(ground.nodes.is_empty() and ground.neighbours.is_empty(), "%s: no walkway" % label)
	t.check(ground.blocks.is_empty(), "%s: no blocks" % label)
	t.check(ground.buildings.is_empty() and ground.lots.is_empty(), "%s: no towers or lots" % label)
	t.check(ground.solids.is_empty(), "%s: no solids (%s)" % [label, ground.solids])
	t.check(ground.rooms.is_empty(), "%s: no rooms to hide in" % label)
	t.check(ground.house == house, "%s: its house is %s, not %s" % [label, house, ground.house])
	t.check(ground.bounds == Rect2(), "%s: no bounds (%s)" % [label, ground.bounds])


## Two footprints as Navigation gives them: one in the street, one inside `building`.
func _footprints(building: Rect2) -> Array:
	return [IN_THE_STREET, Rect2(building.get_center(), Vector2(6, 6))].map(
		func(rect: Rect2) -> PackedVector2Array:
			return PackedVector2Array([
				rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y),
			]),
	)


func _rect_of(record: Dictionary) -> Rect2:
	return record["rect"]
