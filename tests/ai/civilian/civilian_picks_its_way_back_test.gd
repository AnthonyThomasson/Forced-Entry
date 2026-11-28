extends GameTest
## #270, docs/civilians.md: how a civilian off its walkway gets back: to its own block's edges, by
## a route through no building, and straight back when it is thrown off the edge it walks. Walked
## on grounds of the test's own, laid on an open stretch of a district's road.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## A ring's half length along the road.
const HALF := 80.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walks back to its own block, round no building",
		"description": "A civilian off the walkway goes to an edge of its own block by a route "
			+ "through no building, and back to the edge it was thrown off.",
		"tags": ["ai", "civilian", "district", "walkway", "navigation"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var road := _road(t.world.district)
	if not t.require(road.size.x > 0.0, "premise: an open road"):
		return
	var along := Vector2.RIGHT if road.size.x > road.size.y else Vector2.DOWN
	var at := Transform2D(along, along.orthogonal(), road.get_center())
	await _round_a_building(t, at)
	await _in_its_own_block(t, at)
	await _after_a_throw(t, at)


## The nearest edge lies through a building: it takes another and never enters it.
func _round_a_building(t: TestContext, at: Transform2D) -> void:
	var ground := _ground(at, [[-HALF, 50], [HALF, 50], [HALF, -80], [-HALF, -80]], [0, 0, 0, 0])
	var body := at * Rect2(-HALF * 0.6, 15, HALF * 1.2, 20)
	ground["buildings"] = [body]
	var civ := _put(t, at, ground, Vector2.ZERO)
	var inside := { "ever": false }
	# It reaches one of the three other sides first.
	var back := func() -> bool:
		inside["ever"] = inside["ever"] or body.has_point(civ.global_position)
		var local: Vector2 = at.affine_inverse() * civ.global_position
		return absf(local.x) > HALF - 5.0 or local.y < -70.0
	t.check(await t.until(back, 6.0), "it takes another side (at %s)" % _local(at, civ))
	t.check(not inside["ever"], "it never enters the building")


## Its block's nearest side is sealed and another block's edge is nearer than its next side.
func _in_its_own_block(t: TestContext, at: Transform2D) -> void:
	var ground := _ground(
		at,
		[[-HALF, 30], [HALF, 30], [HALF, 90], [-HALF, 90], [-HALF, -50], [HALF, -50]],
		[0, 0, 0, 0, 1, 1],
	)
	ground["solids"] = [at * Rect2(-10, -12, 20, 84)]
	var civ := _put(t, at, ground, Vector2.ZERO)
	var low := { "y": 0.0 }
	var back := func() -> bool:
		var y: float = (at.affine_inverse() * civ.global_position).y
		low["y"] = minf(low["y"], y)
		return y > 40.0
	t.check(await t.until(back, 6.0), "it goes to its own block (at %s)" % _local(at, civ))
	t.check(low["y"] > -20.0, "it did not set out over the road (%.0f)" % low["y"])


## Thrown well off the edge it walks, it walks straight back before it goes on.
func _after_a_throw(t: TestContext, at: Transform2D) -> void:
	var ground := _ground(at, [[HALF * 2.0, -80], [-HALF * 2.0, -80]], [0, 0])
	var civ := _put(t, at, ground, Vector2(HALF, -80))
	t.controller(&"civ", &"head_for").head_for(0, 1)
	await t.seconds(0.5)
	var from := Vector2((at.affine_inverse() * civ.global_position).x, 80.0)
	civ.global_position = at * from
	await t.seconds(1.0)
	var moved: Vector2 = at.affine_inverse() * civ.global_position - from
	t.check(
		moved.y < -30.0 and absf(moved.x) < absf(moved.y) * 0.5,
		"it walks straight back to its edge (moved %s)" % moved.round(),
	)


## Civilian at `local` (the road's frame `at`) walking `ground`.
func _put(t: TestContext, at: Transform2D, ground: Dictionary, local: Vector2) -> Node2D:
	var civ := t.actor(&"civ")
	t.controller(&"civ", &"walk_on").walk_on(ground, 5)
	civ.global_position = at * local
	return civ


## A ground of the nodes `spots` (the road's frame), those of one of `blocks` joined in a ring.
func _ground(at: Transform2D, spots: Array, blocks: Array) -> Dictionary:
	var nodes := PackedVector2Array()
	var neighbours: Array = []
	for i in spots.size():
		nodes.append(at * Vector2(spots[i][0], spots[i][1]))
		var mine: Array = range(spots.size()).filter(
			func(j: int) -> bool: return blocks[j] == blocks[i],
		)
		var k := mine.find(i)
		var both := [mine[(k + 1) % mine.size()], mine[(k + mine.size() - 1) % mine.size()]]
		neighbours.append(both if mine.size() > 2 else [both[0]])
	return {
		"nodes": nodes, "neighbours": neighbours, "blocks": PackedInt32Array(blocks),
		"buildings": [], "solids": [],
	}


func _local(at: Transform2D, civ: Node2D) -> Vector2:
	return (at.affine_inverse() * civ.global_position).round()


## An inner road's rect, wide enough for the rings.
func _road(district: Node2D) -> Rect2:
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var rect: Rect2 = piece["rect"]
		var wide := minf(rect.size.x, rect.size.y)
		var long := maxf(rect.size.x, rect.size.y)
		if piece["role"] == "road" and wide >= 190.0 and long >= HALF * 3.5:
			return rect
	return Rect2()
