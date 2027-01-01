extends GameTest
## Every road of a district has a driving width of 340 px, two lanes of 170 (#343): at the
## config's own widths, with curbside parking on and off, every road tile of many seeds is 340 px
## across, and so is the road that runs out through each of the eight checkpoints (#344,
## `checkpoint_floors`). And each of a district's eight roads has its own width (#294):
## `WorldGenDistrictConfig`'s `road_widths_across` (the four roads along y, left to right) and
## `road_widths_down` (the four along x, top to bottom). Widening one road widens that road alone
## and moves what lies past it: its junctions, road tiles, crossings, landings, the walkway's
## crossing edges and the parting of the shell ring follow it, and its crossings, lane dashes and
## lane glyphs stay laid along it even where a tile is wider than it is long. Read through
## `DistrictLayout.compute`, `DistrictWalkways.build` and a built district's street floors
## (`DistrictReads`). Every crossing and glyph it lays is of a size
## `DistrictPrewarm.street_requests` warms, so none is painted cold.
## The case on an outer road checks only the reported widths and the district's growth, not that
## road's junctions, tiles, crossings or landings.
## Re-pinned for #343: the usual width of the widening cases is 340 px, not 200, and each widens
## past it, up to `tile_max` (360).

const District := preload("res://tests/_worldgen/district_probe.gd")
const StreetMesh := preload("res://scenes/objects/art/street_mesh.gd")
const SEED := 1
## A road's two driving lanes together (px): 170 each.
const DRIVING := 340.0
## The seeds whose roads are held to it.
const SEEDS := 40
## The places a district has for a checkpoint: both ends of the four roads between blocks.
const PLACES := 8
## The spec's numbers (px): the street's width, the sidewalk's depth, a crossing's reach, how far
## in from the curb the walkway runs, how long a lane glyph is, and how near a road's middle the
## shells beside it end.
const STREET := 340.0
const SIDEWALK := 80.0
const REACH := 58.0
const WALKWAY_IN := 40.0
const GLYPH := 124.0
const SHELL_PART := 20.0
## `[the roads are along y, which of the four, its width]`: an inner road each way, each wider
## than some of this seed's road tiles are long and no wider than a floor may be.
const CASES := [[true, 1, 360.0], [false, 2, 350.0]]
## The last road along x, on the district's far edge.
const OUTER_CASE := [false, 3, 355.0]
## A lane dash and its paint lie this near (px) the road's middle line.
const MIDDLE := 6.0


func describe() -> Dictionary:
	return {
		"name": "Roads drive 340 px wide, and widening one widens all that is built from it",
		"description": "Every road tile takes two 170 px lanes at the default widths. One road "
			+ "wider: its junctions, tiles, crossings, landings, walkway crossings and painted "
			+ "marks follow it; the other seven stay as they were.",
		"tags": ["worldgen", "district", "street", "crossing", "walkway"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	# The plain grid: curbside parking has its own test (`worldgen/district_curbs`).
	s.switch(&"worldgen.curbs", false)


func run(t: TestContext) -> void:
	_check_two_lanes(t)
	# The usual widths, whatever the config's own: the plain layout is computed at them.
	_set_widths(_widths(), _widths())
	var plain := DistrictLayout.compute(SEED, "")
	for case: Array in CASES:
		var road := _widen(t, case)
		var layout := DistrictLayout.compute(SEED, "")
		road.at = _line(layout, road, case[1])
		_check_moved(t, road, plain, layout)
		_check_junctions(t, road, layout)
		var landings := _check_tiles(t, road, layout)
		_check_walkway(t, road, layout, landings)
		_check_shells(t, road, layout)
		var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
		_check_built(t, road, district)
		_check_warmed(t, road, district)
		district.queue_free()
		await t.frames(2)
	var outer := _widen(t, OUTER_CASE)
	_check_moved(t, outer, plain, DistrictLayout.compute(SEED, ""))


## At the config's own widths, with curbside parking off and on, every road tile (the driving lanes
## alone: a parked side is a floor of its own) of every seed is two lanes of 170 px across, and so
## is every road floor out through a checkpoint, with all eight places open.
func _check_two_lanes(t: TestContext) -> void:
	for parked: bool in [false, true]:
		var since := StaticLedger.mark()
		StaticLedger.override(WorldGenCurbConfig, &"enabled", parked)
		StaticLedger.override(WorldGenCheckpointConfig, &"count", PLACES)
		for district_seed in range(1, SEEDS + 1):
			var layout := DistrictLayout.compute(district_seed, "")
			var at := "seed %d, curbs %s" % [district_seed, "on" if parked else "off"]
			_check_across(t, "%s: road tiles" % at, _of_role(layout, "road"))
			var out: Array = (layout["checkpoint_floors"] as Array).filter(
				func(p: Dictionary) -> bool: return p["role"] == "checkpoint_road",
			)
			var places := {}
			for piece: Dictionary in out:
				places[piece["place"]] = true
			t.check(places.size() == PLACES, "%s: %d checkpoint roads" % [at, places.size()])
			_check_across(t, "%s: checkpoint road floors" % at, out)
		StaticLedger.put_back(since)


## Every one of the road floors `pieces` is `DRIVING` across.
func _check_across(t: TestContext, at: String, pieces: Array) -> void:
	var narrowest := INF
	var widest := -INF
	for piece: Dictionary in pieces:
		var size: Vector2 = (piece["rect"] as Rect2).size
		var across := size.y if piece["along_x"] else size.x
		narrowest = minf(narrowest, across)
		widest = maxf(widest, across)
	t.check(
		absf(narrowest - DRIVING) <= 0.01 and absf(widest - DRIVING) <= 0.01,
		"%s are %.1f to %.1f across" % [at, narrowest, widest],
	)


## Widen the road of `case` alone, and check the layout reports it so.
func _widen(t: TestContext, case: Array) -> Road:
	var road := Road.new()
	road.vertical = case[0]
	road.width = case[2]
	road.label = "road %d along %s at %.0f" % [case[1], "y" if road.vertical else "x", road.width]
	var widened := _widths()
	widened[case[1]] = road.width
	var across := widened if road.vertical else _widths()
	var down := _widths() if road.vertical else widened
	_set_widths(across, down)
	var reported: Variant = DistrictLayout.compute(SEED, "").get("roads")
	t.check(
		reported == { "across": across, "down": down },
		"%s: the layout reports %s" % [road.label, reported],
	)
	return road


## The four usual widths of the roads of one way.
func _widths() -> Array[float]:
	return [STREET, STREET, STREET, STREET]


func _set_widths(across: Array[float], down: Array[float]) -> void:
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", across)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", down)


## Where road `index` starts across itself: the `index`th of the junctions' distinct positions.
func _line(layout: Dictionary, road: Road, index: int) -> float:
	var lines: Array = []
	for piece: Dictionary in _of_role(layout, "junction"):
		var at := road.across((piece["rect"] as Rect2).position)
		if not lines.has(at):
			lines.append(at)
	lines.sort()
	return lines[index]


func _of_role(layout: Dictionary, role: String) -> Array:
	return (layout["streets"] as Array).filter(
		func(p: Dictionary) -> bool: return p["role"] == role,
	)


## The district grows by what the road grew, across it only.
func _check_moved(t: TestContext, road: Road, plain: Dictionary, layout: Dictionary) -> void:
	var grown: Vector2 = (layout["extent"] as Rect2).size - (plain["extent"] as Rect2).size
	t.expect_near(
		road.across(grown), road.width - STREET, 0.01, "%s: the growth across" % road.label,
	)
	t.expect_near(road.along(grown), 0.0, 0.01, "%s: the growth along" % road.label)


## The road's four junctions are its width across it and the crossing street's along it; the other
## twelve are square.
func _check_junctions(t: TestContext, road: Road, layout: Dictionary) -> void:
	var on_road := 0
	var junctions := _of_role(layout, "junction")
	for piece: Dictionary in junctions:
		var rect: Rect2 = piece["rect"]
		var mine := is_equal_approx(road.across(rect.position), road.at)
		on_road += 1 if mine else 0
		t.check(
			is_equal_approx(road.across(rect.size), road.width if mine else STREET)
				and is_equal_approx(road.along(rect.size), STREET),
			"%s: the junction at %s is %s" % [road.label, rect.position, rect.size],
		)
	t.check(
		on_road == 4 and junctions.size() == 16,
		"%s: %d of %d junctions on the road" % [road.label, on_road, junctions.size()],
	)


## Every road tile: the widened road's are its width across, the other roads' the street's. The
## road's crossings lie at the ends along it, each with a landing across its whole width and the
## sidewalk at both sides. Returns those landings as expected.
func _check_tiles(t: TestContext, road: Road, layout: Dictionary) -> Array:
	var expected: Array = []
	var flat := false
	for piece: Dictionary in _of_role(layout, "road"):
		var rect: Rect2 = piece["rect"]
		if not is_equal_approx(road.across(rect.position), road.at):
			t.check(
				is_equal_approx(rect.size.x, STREET) or is_equal_approx(rect.size.y, STREET),
				"%s: another road's tile is %s" % [road.label, rect.size],
			)
			continue
		t.check(
			is_equal_approx(road.across(rect.size), road.width),
			"%s: its tile at %s is %s" % [road.label, rect.position, rect.size],
		)
		flat = flat or road.width > road.along(rect.size)
		for crossing: Dictionary in piece["crossings"]:
			expected.append(_landing(t, road, rect, crossing["side"]))
	t.check(expected.size() == 6, "%s: %d crossings, not 6" % [road.label, expected.size()])
	t.require(flat, "premise: %s has a tile wider than it is long" % road.label)
	var landings: Array = layout["landings"]
	for want: Rect2 in expected:
		t.check(
			landings.any(func(l: Rect2) -> bool: return l.is_equal_approx(want)),
			"%s: no landing %s" % [road.label, want],
		)
	return expected


## The landing of the crossing at the `side` end of the road tile `rect`, which must be one of the
## ends along the road.
func _landing(t: TestContext, road: Road, rect: Rect2, side: Vector2) -> Rect2:
	t.check(
		is_equal_approx(road.across(side), 0.0),
		"%s: the tile at %s has a crossing on its %s side" % [road.label, rect.position, side],
	)
	var from := road.along(rect.position)
	if road.along(side) > 0.0:
		from = road.along(rect.end) - REACH
	var across := road.across(rect.position) - SIDEWALK
	var span := road.across(rect.size) + SIDEWALK * 2.0
	if road.vertical:
		return Rect2(across, from, span, REACH)
	return Rect2(from, across, REACH, span)


## The walkway's six edges over the road span it from sidewalk to sidewalk, each inside one of
## its `landings`.
func _check_walkway(t: TestContext, road: Road, layout: Dictionary, landings: Array) -> void:
	var graph := DistrictWalkways.build(layout, Vector2.ZERO)
	var nodes: PackedVector2Array = graph["nodes"]
	var over: Array = []
	for i in nodes.size():
		for j: int in graph["neighbours"][i]:
			# Each edge once: from short of the road to past it.
			if (road.across(nodes[i]) < road.at
					and road.across(nodes[j]) > road.at + road.width):
				over.append([nodes[i], nodes[j]])
	t.check(over.size() == 6, "%s: %d walkway crossings, not 6" % [road.label, over.size()])
	for edge: Array in over:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var at := "%s: the walkway edge %s to %s" % [road.label, a, b]
		t.expect_near(a.distance_to(b), road.width + WALKWAY_IN * 2.0, 0.01, at)
		t.check(
			landings.any(
				func(l: Rect2) -> bool:
					return l.grow(0.5).has_point(a) and l.grow(0.5).has_point(b),
			),
			"%s leaves the crossings" % at,
		)


## Past the road's ends, the ring of shells parts at its middle.
func _check_shells(t: TestContext, road: Road, layout: Dictionary) -> void:
	var middle := road.at + road.width * 0.5
	var shells: Array = layout["shells"]
	var before := shells.any(
		func(s: Rect2) -> bool:
			var gap := middle - road.across(s.end)
			return gap >= 0.0 and gap <= SHELL_PART,
	)
	var after := shells.any(
		func(s: Rect2) -> bool:
			var gap := road.across(s.position) - middle
			return gap >= 0.0 and gap <= SHELL_PART,
	)
	t.check(before and after, "%s: the shells do not part at %.1f" % [road.label, middle])


## The built road's floors: each is the road's width, with its marks laid along it.
func _check_built(t: TestContext, road: Road, district: Node2D) -> void:
	var floors := DistrictReads.get_district_street(district).filter(
		func(p: Dictionary) -> bool:
			return p["role"] == "road" and is_equal_approx(road.across(p["node"].size), road.width),
	)
	t.check(floors.size() >= 6, "%s: only %d floors built" % [road.label, floors.size()])
	var dashes := 0
	for piece: Dictionary in floors:
		var node: Node2D = piece["node"]
		var at := "%s: the %s floor at %s" % [road.label, node.size, node.position]
		var layer := node.get_node("StreetMarks")
		_check_ends(t, road, at, layer)
		dashes += _check_dashes(t, road, at, layer)
		_check_paint(t, road, at, node)
	t.check(dashes > 0, "%s: no lane dashes" % road.label)


## The crossings of a road floor's marks `layer` span the road; each glyph lies along it in one
## lane.
func _check_ends(t: TestContext, road: Road, at: String, layer: Node) -> void:
	for strip: Rect2 in layer.laid("crossing"):
		t.check(
			is_equal_approx(road.across(strip.size), road.width)
				and is_equal_approx(road.along(strip.size), REACH),
			"%s: its crossing is %s" % [at, strip],
		)
	for glyph: Rect2 in layer.laid("glyph"):
		var one_lane := (
			road.across(glyph.end) <= road.width * 0.5
			or road.across(glyph.position) >= road.width * 0.5
		)
		t.check(
			one_lane and is_equal_approx(road.along(glyph.size), GLYPH),
			"%s: its glyph %s is not in one lane along the road" % [at, glyph],
		)


## The dashes of a road floor's marks `layer` lie along the road down its middle; how many.
func _check_dashes(t: TestContext, road: Road, at: String, layer: Node) -> int:
	var dashes: Array = layer.decals().filter(
		func(mark: Array) -> bool: return mark[2] == &"dash",
	)
	for mark: Array in dashes:
		var dash: Rect2 = mark[1]
		t.check(
			road.along(dash.size) > road.across(dash.size)
				and absf(road.across(dash.get_center()) - road.width * 0.5) <= MIDDLE,
			"%s: its dash %s is not down the middle" % [at, dash],
		)
	return dashes.size()


## Past the crossings' strips at its ends, the floor's mesh paints only the lane, down the road's
## middle.
func _check_paint(t: TestContext, road: Road, at: String, node: Node2D) -> void:
	var mesh := StreetMesh.build(node)
	var points := PackedVector3Array()
	var paint := mesh.get_node_or_null("Paint") as MeshInstance3D
	if paint != null:
		for surface in paint.mesh.get_surface_count():
			points.append_array(paint.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var length := road.along(node.size)
	var lane := 0
	var off := 0
	for v in points:
		var p := Vector2(v.x, v.z)
		if road.along(p) <= REACH or road.along(p) >= length - REACH:
			continue
		if absf(road.across(p) - road.width * 0.5) <= MIDDLE:
			lane += 1
		else:
			off += 1
	t.check(lane > 0 and off == 0, "%s: %d paint points on the lane, %d off it" % [at, lane, off])
	mesh.free()


## Every crossing and lane glyph laid anywhere in the district, taken across by along its road, is a
## size the pre-warm asks that painter for.
func _check_warmed(t: TestContext, road: Road, district: Node2D) -> void:
	var warmed := { "crossing": [], "glyph": [] }
	var painters := { "crossing_painter.gd": "crossing", "road_glyph_painter.gd": "glyph" }
	for request: Dictionary in DistrictPrewarm.street_requests():
		var file := (request["painter"] as Script).resource_path.get_file()
		if painters.has(file):
			warmed[painters[file]].append(request["size"])
	var laid := 0
	var cold := {}
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if piece["role"] != "road" or layer == null:
			continue
		var node: Node2D = piece["node"]
		for kind: String in warmed:
			for mark: Rect2 in layer.laid(kind):
				# Across the road by along it, however it runs.
				var size := Vector2(
					mark.size.y,
					mark.size.x,
				) if node.marks["along_x"] else mark.size
				laid += 1
				if not warmed[kind].any(func(w: Vector2) -> bool: return w.is_equal_approx(size)):
					cold["%s %s" % [kind, size]] = true
	t.check(laid > 0 and cold.is_empty(), "%s: painted cold: %s" % [road.label, cold.keys()])


## The road a case widens.
class Road:
	var label: String
	## It runs along y (else along x).
	var vertical: bool
	var width: float
	## Where it starts, across itself, in the layout's frame.
	var at := 0.0

	## `v`'s part across the road.
	func across(v: Vector2) -> float:
		return v.x if vertical else v.y

	## `v`'s part along it.
	func along(v: Vector2) -> float:
		return v.y if vertical else v.x
