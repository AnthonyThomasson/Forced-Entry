extends GameTest
## Security checkpoints (#344), the ground: road and pavement run out of the district at each, under
## the tunnel to its closed end, with a crossing in front of the arms and the junction arm's paint.
## The district's own streets, their paint, its bounds and what civilians start on are as in a
## district without checkpoints, and no lamp or clutter stands on the way to a gate. Read through
## `DistrictReads.get_checkpoints`, `get_checkpoint_ground`, `get_district_street`, a floor's
## `StreetMarks.laid` and `DistrictLayout.compute` (`landings`, the lamp and clutter keepouts).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const SEEDS := [1, 2, 3]
## The spec's numbers (px): the arms' depth and their posts' half depth, a crossing's reach, a
## wall's half thickness, the most a road floor and a pavement floor measure on a side.
const ARM := 290.0
const POST_HALF := 11.0
const REACH := 58.0
const HALF_WALL := 6.0
const ROAD_TILE := 360.0
const WALK_TILE := 720.0
## How far apart the sampled points of a checkpoint's ground are.
const STEP := 16.0
## A walker's room either side of its way (px).
const WALKER := 16.0
const SIDEWALK := 80.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's floors run to its tunnel's closed end and change no other floor",
		"description": "Every point of the opening has one floor, road or pavement, to the back "
			+ "wall; a crossing lies in front of the arms; the district's streets, marks and "
			+ "bounds are those of a district without checkpoints.",
		"tags": ["worldgen", "district", "checkpoint", "street", "crossing"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.set_static(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)


func run(t: TestContext) -> void:
	for district_seed: int in SEEDS:
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
		var closed := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		var before := _streets(closed)
		var bounds := WorldGen.district_bounds(closed)
		closed.queue_free()
		await t.frames(2)
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", true)
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		var at := "seed %d" % district_seed
		var after := _streets(district)
		t.check(after.size() == before.size(), "%s: %d streets, not %d" % [
			at, after.size(), before.size(),
		])
		for i in mini(after.size(), before.size()):
			if not _same_floor(after[i], before[i]):
				t.check(false, "%s: a street changed: %s, was %s" % [at, after[i], before[i]])
				break
		t.check(WorldGen.district_bounds(district) == bounds, "%s: its bounds changed" % at)
		var records := DistrictReads.get_checkpoints(district)
		var ground := DistrictReads.get_checkpoint_ground(district)
		if not t.check(ground.size() == records.size(), "%s: %d grounds" % [at, ground.size()]):
			return
		for i in records.size():
			var name := "%s, place %d" % [at, records[i]["place"]]
			_check_covered(t, name, records[i], ground[i])
			_check_sizes(t, name, ground[i])
			_check_closed(t, name, records[i], ground[i])
			var crossings := _check_paint(t, name, records[i], ground[i])
			_check_kept_out(t, name, district_seed, i, crossings)
			_check_way_clear(t, name, records[i], district)
		district.queue_free()
		await t.frames(2)


## What a district's streets are: each floor's rect and marks.
func _streets(district: Node2D) -> Array:
	return DistrictReads.get_district_street(district).map(
		func(p: Dictionary) -> Array: return [p["kind"], p["role"], p["rect"], p["node"].marks],
	)


## Whether two floors of `_streets` are one: the rects within a float's step (a floor that now has
## another beginning at its edge reaches exactly there) and the same marks.
func _same_floor(a: Array, b: Array) -> bool:
	return (
		a[0] == b[0] and a[1] == b[1] and (a[2] as Rect2).is_equal_approx(b[2]) and a[3] == b[3]
	)


## Every point between the opening's walls, out to the tunnel's end, has one floor: asphalt on the
## driving lanes, pavement beside them.
func _check_covered(t: TestContext, at: String, record: Dictionary, ground: Dictionary) -> void:
	var frame: Transform2D = record["frame"]
	var bare: Array = []
	var x: float = record["left"] + 1.0
	while x < record["right"]:
		var y: float = record["end_y"] + 1.0
		while y < 0.0:
			# A point on the lanes' edge is on both floors' borders.
			if absf(absf(x) - record["half"]) < 0.5:
				y += STEP
				continue
			var p := frame * Vector2(x, y)
			var on := (ground["floors"] as Array).filter(
				func(f: Dictionary) -> bool: return (f["rect"] as Rect2).has_point(p),
			)
			var kind := "street" if absf(x) < record["half"] else "sidewalk"
			if on.size() != 1 or on[0]["kind"] != kind:
				bare.append(Vector2(x, y))
			y += STEP
		x += STEP
	t.check(bare.is_empty(), "%s: %d points without their floor, the first %s" % [
		at, bare.size(), bare.slice(0, 3),
	])


func _check_sizes(t: TestContext, at: String, ground: Dictionary) -> void:
	for piece: Dictionary in ground["floors"]:
		var rect: Rect2 = piece["rect"]
		var most := ROAD_TILE if piece["kind"] == "street" else WALK_TILE
		t.check(maxf(rect.size.x, rect.size.y) <= most + 0.5, "%s: a floor %s" % [at, rect.size])


## The tunnel ends in a closed building from wall to wall of the opening, its near face at the end.
func _check_closed(t: TestContext, at: String, record: Dictionary, ground: Dictionary) -> void:
	var frame: Transform2D = record["frame"]
	var back: Dictionary = ground["back"]
	var own: Rect2 = frame.affine_inverse() * (back["rect"] as Rect2)
	t.expect_near(own.end.y + HALF_WALL, record["end_y"], 0.01, "%s: the back wall's face" % at)
	t.expect_near(own.position.x - HALF_WALL, record["left"], 0.01, "%s: its left" % at)
	t.expect_near(own.end.x + HALF_WALL, record["right"], 0.01, "%s: its right" % at)
	var standing := 0.0
	for seg: PackedVector2Array in back["node"].wall_segments():
		standing += seg[0].distance_to(seg[1])
	t.check(
		(back["node"].openings as Array).is_empty()
			and absf(standing - 2.0 * (own.size.x + own.size.y)) <= 1.0,
		"%s: the back is not closed" % at,
	)


## Two crossings lie across the driving lanes, one at the junction and one in front of the arms, and
## between them the lane glyph of the way into the district. Returns the crossings, own frame.
func _check_paint(t: TestContext, at: String, record: Dictionary, ground: Dictionary) -> Array:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var crossings: Array = []
	var glyphs: Array = []
	for piece: Dictionary in ground["floors"]:
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer == null:
			continue
		var origin: Vector2 = piece["node"].global_position
		for pair: Array in [["crossing", crossings], ["glyph", glyphs]]:
			for mark: Rect2 in layer.laid(pair[0]):
				pair[1].append(back * Rect2(origin + mark.position, mark.size))
	if not t.check(crossings.size() == 2 and glyphs.size() == 1,
			"%s: %d crossings, %d glyphs" % [at, crossings.size(), glyphs.size()]):
		return crossings
	crossings.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y > b.position.y)
	for strip: Rect2 in crossings:
		t.expect_near(strip.position.x, -record["half"], 0.5, "%s: a crossing's side" % at)
		t.expect_near(strip.size.x, record["half"] * 2.0, 0.5, "%s: a crossing's width" % at)
		t.expect_near(strip.size.y, REACH, 0.5, "%s: a crossing's reach" % at)
	t.expect_near((crossings[0] as Rect2).end.y, 0.0, 0.5, "%s: the junction arm's crossing" % at)
	var front: Rect2 = crossings[1]
	t.check(
		front.position.y >= -ARM + POST_HALF and front.end.y < -ARM / 2.0,
		"%s: the crossing %s is not just in front of the arms" % [at, front],
	)
	var glyph: Rect2 = glyphs[0]
	t.check(
		glyph.end.x <= 0.5 and not glyph.intersects(crossings[0]) and not glyph.intersects(front),
		"%s: the glyph %s is not in the lane in, clear of the crossings" % [at, glyph],
	)
	return crossings


## Each of `crossings` (own frame), with the pavement at both its ends, is one of the layout's
## keepouts of the `i`th checkpoint of `district_seed`.
func _check_kept_out(
	t: TestContext,
	at: String,
	district_seed: int,
	i: int,
	crossings: Array,
) -> void:
	var layout := DistrictLayout.compute(district_seed, "")
	var back: Transform2D = (layout["checkpoints"][i]["frame"] as Transform2D).affine_inverse()
	for strip: Rect2 in crossings:
		var wanted := strip.grow_individual(SIDEWALK, 0, SIDEWALK, 0).grow(-0.5)
		t.check(
			(layout["landings"] as Array).any(
				func(r: Rect2) -> bool: return (back * r).encloses(wanted),
			),
			"%s: the crossing %s is no keepout" % [at, strip],
		)


## No street lamp or clutter meets a walker on the way from the gate to the walkways.
func _check_way_clear(t: TestContext, at: String, record: Dictionary, district: Node2D) -> void:
	var path: PackedVector2Array = record["link"]["path"]
	var pieces: Array = WorldGen.get_streetlights(district) + WorldGen.get_clutter(district)
	for piece: Dictionary in pieces:
		var spot: Vector2 = (piece["node"] as Node2D).global_position
		for i in path.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(spot, path[i], path[i + 1])
			t.check(near.distance_to(spot) > WALKER, "%s: %s stands on the way" % [at, spot])
