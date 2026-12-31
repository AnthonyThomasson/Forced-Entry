extends GameTest
## #270: where a match's civilians start and what they are. A declared count of them, twice a
## match's 100 so that the draws reach every place the rules shut (the front door's strip, the
## ground under the towers, the lamps and clutter, each other), stands on the district's sidewalks,
## off every tower's body, out of the straight strip of the house's front door, and clear of solid
## furniture and of each other. Each is on no side: no squad has it; it carries nothing but its bare
## hands, wears no armour, and is drawn in one of the crew looks with a seed of its own.
##
## Keeping clear of the human and of the combatants shows only where they stand in a civilian's way,
## so two more matches of the seed are built: one with nobody else, then one with the human (an
## invader) pinned on the first civilian's spot of that match and a defender on the second's.
##
## The front door's strip takes about one draw in a hundred of a district's sidewalks, too few to
## show the rule there; the narrow ring round a lone house puts it in the way far more often, so
## lone houses of several seeds, crowded with civilians, are checked for it too. So are districts
## of seeds whose crowds draw a spot by a loading zone's inner corner, where a body can hang over
## the road with all four of its sides on the sidewalk.

const District := preload("res://tests/_worldgen/district_probe.gd")
const MainProbe := preload("res://tests/_main/main_probe.gd")
const CHARACTER := preload("res://scenes/character/character_base.tscn")
## The match spec's default `spawn_clearance` (px off solid furniture), less float rounding.
const OFF_FURNITURE := 19.9
## Civilians of the two pinned matches.
const FEW := 20
## The lone houses checked for the front door's strip, and the civilians each is asked for.
const LONE_SEEDS := [7, 1, 2, 3]
const CROWD := 40
const SEED := 7
## The seeds of the districts checked for bodies over a corner of the road.
const CORNER_SEEDS := [1, 5]
const PLAN := "garage_home"
const COUNT := 200
## Twice the match's spawn clearance (20 px), less float rounding.
const APART := 39.9
## Half a civilian's width (px): this much of the ground round its centre is its body's.
const BODY := 14.0
## A tower's body: its wall (6 px) and the podium band (20 px) round its rooms.
const TOWER_BODY := 26.0
## The crew looks the civilians borrow.
const LOOKS := [&"merc", &"borg"]


func describe() -> Dictionary:
	return {
		"name": "Civilians start on the sidewalks, clear of everyone, empty-handed",
		"description": "A district match with a declared count of civilians: on sidewalk ground, "
			+ "off the towers, the front-door strip and the furniture, apart from each other, the "
			+ "human and the combatants; unarmed, unarmoured, in crew looks, on no side.",
		"tags": ["setup", "match", "district", "civilian", "spawn"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, PLAN)
	s.von_down()
	s.declared_match({ "civilians": COUNT })


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	var civilians: Array = handle.crowd.civilians
	if not t.require(civilians.size() == COUNT, "%d civilians stand" % civilians.size()):
		return
	_check_ground(t, handle, civilians)
	_check_furniture(t, civilians)
	_check_apart(t, civilians, civilians)
	var seeds := {}
	for civilian: Node2D in civilians:
		_check_kit(t, civilian)
		seeds[civilian.wardrobe.look_seed] = true
		t.check(LOOKS.has(civilian.wardrobe.style), "%s is drawn in a crew look" % civilian.name)
	t.expect_eq(seeds.size(), COUNT, "each has a look seed of its own")
	for squad: Node in handle.squads.values():
		for member: Node in squad.members():
			t.check(not civilians.has(member), "%s is in no squad" % member.name)
	await _check_pinned(t)
	await _check_lone_strips(t)
	await _check_corners(t)


## Every civilian on a sidewalk, the whole of its body, off the towers and out of the front door's
## strip.
func _check_ground(t: TestContext, handle: MatchHandle, civilians: Array) -> void:
	var streets := DistrictReads.get_district_street(handle.district)
	var towers := DistrictReads.get_towers(handle.district)
	var fronts: Array = handle.doorways.openings().filter(
		func(o: Dictionary) -> bool: return o["front"],
	)
	var front: Dictionary = fronts[0]
	var along := (front["outward"][0] as Vector2).orthogonal()
	var off_walk: Array = []
	var over_kerb: Array = []
	var in_tower: Array = []
	var in_strip: Array = []
	for civilian: Node2D in civilians:
		var at := civilian.global_position
		if not District.covered(streets, at, "sidewalk"):
			off_walk.append(civilian.name)
		if not _body_covered(streets, at):
			over_kerb.append("%s at %s" % [civilian.name, at.round()])
		for tower: Dictionary in towers:
			if (tower["rect"] as Rect2).grow(TOWER_BODY).has_point(at):
				in_tower.append(civilian.name)
		if absf((at - front["pos"]).dot(along)) <= float(front["width"]) / 2.0:
			in_strip.append(civilian.name)
	t.check(off_walk.is_empty(), "all start on a sidewalk (off it: %s)" % str(off_walk))
	t.check(over_kerb.is_empty(), "no body starts over the kerb: %d, the first %s" % [
		over_kerb.size(), str(over_kerb.slice(0, 5)),
	])
	t.check(in_tower.is_empty(), "none in a tower's body (%s)" % str(in_tower))
	t.check(in_strip.is_empty(), "none in the front door's strip (%s)" % str(in_strip))


## Whether the sidewalks of `streets` hold all of the square the body of one standing at `at`
## fills: their parts of it add up to the whole (floors do not overlap).
func _body_covered(streets: Array, at: Vector2) -> bool:
	var body := Rect2(at, Vector2.ZERO).grow(BODY)
	var held := 0.0
	for piece: Dictionary in streets:
		if piece["kind"] == "sidewalk":
			held += body.intersection(piece["rect"]).get_area()
	return held >= body.get_area() - 1.0


## No civilian of the crowded districts of `CORNER_SEEDS` starts with any of its body off the
## sidewalks.
func _check_corners(t: TestContext) -> void:
	for corner_seed: int in CORNER_SEEDS:
		var handle := await _built(t, { "seed": corner_seed, "civilians": COUNT }, null)
		var streets := DistrictReads.get_district_street(handle.district)
		var over := handle.crowd.civilians.filter(
			func(c: Node2D) -> bool: return not _body_covered(streets, c.global_position),
		)
		t.require(
			handle.crowd.civilians.size() == COUNT,
			"premise: seed %d is crowded" % corner_seed,
		)
		t.check(over.is_empty(), "seed %d: %d bodies start over a kerb, the first at %s" % [
			corner_seed, over.size(), over.slice(0, 1).map(
				func(c: Node2D) -> Vector2: return c.global_position,
			),
		])


## Every civilian clear of every solid piece's footprint (lamps and sidewalk clutter among them).
func _check_furniture(t: TestContext, civilians: Array) -> void:
	var holes := NavBuilder.furniture_holes(t.world)
	var walks := DistrictReads.get_district_street(t.world.match_handle.district)
	var on_walks := holes.filter(
		func(hole: PackedVector2Array) -> bool: return District.covered(walks, hole[0], "sidewalk"),
	)
	if not t.require(on_walks.size() >= 20, "premise: pieces stand on the sidewalks"):
		return
	var crowded: Array = []
	for civilian: Node2D in civilians:
		var at := civilian.global_position
		for hole: PackedVector2Array in holes:
			if _distance_to(at, hole) < OFF_FURNITURE:
				crowded.append("%s at %s" % [civilian.name, at.round()])
				break
	t.check(crowded.is_empty(), "all start clear of furniture (%s)" % str(crowded.slice(0, 5)))


## How far (px) `p` is from the footprint `hole`: 0 inside it.
func _distance_to(p: Vector2, hole: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p, hole):
		return 0.0
	var nearest := INF
	for i in hole.size():
		var next := hole[(i + 1) % hole.size()]
		var on_edge := Geometry2D.get_closest_point_to_segment(p, hole[i], next)
		nearest = minf(nearest, on_edge.distance_to(p))
	return nearest


## Every one of `civilians` clear of every one of `others` but itself.
func _check_apart(t: TestContext, civilians: Array, others: Array) -> void:
	var crowded: Array = []
	for civilian: Node2D in civilians:
		for other: Node2D in others:
			if other != civilian and civilian.global_position.distance_to(
					other.global_position
			) < APART:
				crowded.append("%s by %s" % [civilian.name, other.name])
	t.check(crowded.is_empty(), "all start clear of %s" % str(crowded.slice(0, 5)))


## The human and a defender pinned where civilians stand when nobody else does: none stands there.
func _check_pinned(t: TestContext) -> void:
	var nobody := { "count": 0 }
	var empty := await _built(t, { "defenders": nobody, "invaders": nobody }, null)
	var free: Array = empty.crowd.civilians
	if not t.require(free.size() == FEW, "premise: with nobody else, %d civilians" % FEW):
		return
	var first: Vector2 = (free[0] as Node2D).global_position
	var second: Vector2 = (free[1] as Node2D).global_position
	var human: Node2D = CHARACTER.instantiate()
	human.name = "Human"
	var pinned := await _built(
		t,
		{
			"defenders": { "count": 1, "at": [second] },
			"invaders": nobody,
			"human": { "node": human, "side": &"invader", "at": first },
		},
		human,
	)
	var stood: Array = pinned.crowd.civilians
	var combatants: Array = pinned.combatants
	if not t.require(
			stood.size() == FEW and combatants.size() == 2,
			"premise: the same match with the human and a defender",
	):
		return
	t.check(
		(combatants[0] as Node2D).global_position.distance_to(second) < 1.0
				and human.global_position.distance_to(first) < 1.0,
		"premise: both stand where civilians did",
	)
	_check_apart(t, stood, combatants)


## No civilian round a lone house stands in its front door's strip.
func _check_lone_strips(t: TestContext) -> void:
	for lone_seed: int in LONE_SEEDS:
		var yard := MainProbe.viewport(t)
		var house := WorldGen.generate(lone_seed, PLAN, Vector2(600, 800), yard)
		var world := Node2D.new()
		yard.add_child(world)
		var handle := await MatchBuilder.build(
			MatchBuilder.spec({ "seed": lone_seed, "house": house, "civilians": CROWD }),
			world,
		)
		var civilians: Array = handle.crowd.civilians
		if not t.require(
			civilians.size() >= CROWD * 0.5,
			"premise: seed %d is crowded" % lone_seed,
		):
			return
		var front: Dictionary = handle.doorways.openings().filter(
			func(o: Dictionary) -> bool: return o["front"],
		)[0]
		var along := (front["outward"][0] as Vector2).orthogonal()
		var in_strip := civilians.filter(
			func(c: Node2D) -> bool:
				var off: float = (c.global_position - front["pos"]).dot(along)
				return absf(off) <= float(front["width"]) / 2.0,
		)
		t.check(
			in_strip.is_empty(),
			"seed %d: %d civilians in the front door's strip" % [lone_seed, in_strip.size()],
		)


## The handle of the district match of the seed with `FEW` civilians and `overrides`, in a world of
## its own, `human` (may be null) standing by it until the match takes it in.
func _built(t: TestContext, overrides: Dictionary, human: Node2D) -> MatchHandle:
	var viewport := MainProbe.viewport(t)
	if human != null:
		viewport.add_child(human)
	var world := Node2D.new()
	viewport.add_child(world)
	var asked := { "seed": SEED, "plan": PLAN, "civilians": FEW }
	asked.merge(overrides, true)
	return await MatchBuilder.build(MatchBuilder.spec(asked), world)


## `civilian` carries only its bare hands and wears no armour.
func _check_kit(t: TestContext, civilian: Node) -> void:
	var inventory: CharacterInventory = civilian.inventory
	t.check(
		(
			inventory.current_slot() == ItemRegistry.UNARMED_SLOT
			and inventory.gun_slot() < 0
			and not inventory.has_item(ItemRegistry.FISTS_SLOT)
			and not inventory.has_item(ItemRegistry.KEY_SLOT)
			and not inventory.has_item(ItemRegistry.FRAG_SLOT)
			and not inventory.has_item(ItemRegistry.STUN_SLOT)
		),
		"%s carries only its bare hands" % civilian.name,
	)
	for slot in ["head", "vest", "front_plate", "back_plate"]:
		t.expect_eq(civilian.wardrobe.outfit.worn(slot), &"", "%s: no %s" % [civilian.name, slot])
