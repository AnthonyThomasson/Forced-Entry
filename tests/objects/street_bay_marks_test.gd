extends GameTest
## A parking lot's bay lines (#295, interface 30): a street floor built through `FloorFactory` whose
## `marks.bays` says where they lie: `{ lines, slants, worn, seed, origin, width }`, the `lines`
## rects and the `slants` segments (#296) in the lot's frame, `origin` how far the floor lies into
## it, `width` the slants' own, `worn` and `seed` for the wear. They are painted white and flat on
## the asphalt by the street's mesh, and the floor's `StreetMarks.laid("bay")` says where. Worn
## paint is faded and broken, with oil stains in the bays, all seeded by `marks.seed`; nothing
## solid. Expected numbers are the spec's, not read back from the holders.

## The slanted lines (`marks.bays.slants`, #296) are 4 px wide, the paint's width in the spec.
const SLANT_WIDTH := 4.0
## The road lies this far below the pavement, and its paint floats this far over it.
const KERB := 3.0
const MARK_LIFT := 0.3
const SIZE := Vector2(360, 360)
## Three lines between bays and the line across their backs, in the floor's frame.
const LINES: Array[Rect2] = [
	Rect2(20, 40, 6, 240),
	Rect2(177, 40, 6, 240),
	Rect2(334, 40, 6, 240),
	Rect2(20, 280, 320, 6),
]
## Points in the middle of a bay, off every line.
const BETWEEN: Array[Vector2] = [Vector2(100, 150), Vector2(260, 150), Vector2(180, 330)]


func describe() -> Dictionary:
	return {
		"name": "Bay lines are painted on a lot's asphalt",
		"description": "A street floor's marks.bays lines are painted white and flat on the road "
			+ "and reported by laid(\"bay\"), each floor its own lines; worn paint is faded and "
			+ "broken with oil stains, the same for the same seed.",
		"tags": ["objects", "3d", "render", "street", "parking"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 600))
	s.switch(&"nav.rebake", false)
	s.von_script([])


func run(t: TestContext) -> void:
	await t.frames(3)
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	ObjectMeshes.register(mirror.builders)
	mirror.carry(t.world)
	var fresh := _lot(t, Vector2(2000, 0), LINES, false)
	var other: Array[Rect2] = [Rect2(97, 40, 6, 240)]
	var second := _lot(t, Vector2(2400, 0), other, false)
	await t.frames(3)
	_check_fresh(t, mirror, fresh)
	t.expect_eq(_laid(second), other, "another lot floor lays its own lines")
	var paint := _paint(mirror, second)
	if t.require(paint != null, "the other floor's paint is a Paint mesh"):
		t.check(_painted(paint, Vector2(100, 150)), "its line is painted where it lies")
		t.check(not _painted(paint, Vector2(23, 150)), "and not where the first floor's lie")
	await _check_worn(t, mirror, fresh)
	_check_parts(t)
	await _check_slants(t, mirror)


## Worn floors beside the fresh one: faded, broken, stained, seeded; every seed keeps each line.
func _check_worn(t: TestContext, mirror: MeshCarrier, fresh: Node) -> void:
	var worn := _lot(t, Vector2(2800, 0), LINES, true)
	var twin := _lot(t, Vector2(3200, 0), LINES, true)
	var reseeded := _lot(t, Vector2(3600, 0), LINES, true, 12)
	var many: Array[Node] = [worn]
	for i in 20:
		many.append(_lot(t, Vector2(2000 + 400 * i, 800), LINES, true, 100 + i))
	await t.frames(3)
	t.expect_eq(_laid(twin), _laid(worn), "the same seed wears the paint the same way")
	t.check(_laid(reseeded) != _laid(worn), "another seed wears it another way")
	var full := 0.0
	for line in LINES:
		full += line.get_area()
	for floor_node in many:
		_check_segments(t, _laid(floor_node), full)
	var fresh_paint := _paint(mirror, fresh)
	var paint := _paint(mirror, worn)
	if not t.require(paint != null and fresh_paint != null, "worn paint is a Paint mesh"):
		return
	for segment: Rect2 in _laid(worn):
		t.check(_painted(paint, _on(segment)), "the worn segment %s is painted" % segment)
	t.expect_near(_area(fresh_paint), full, 1.0, "fresh paint covers the whole of every line")
	t.check(_area(paint) < full * 0.92, "and worn paint does not")
	var faded := _colour(paint).get_luminance()
	var ground := Color(0.24, 0.21, 0.17).srgb_to_linear().get_luminance()
	t.check(
		faded < _colour(fresh_paint).get_luminance() * 0.7 and faded > ground * 1.5,
		"worn paint is faded but shows (%.2f)" % faded,
	)
	var stains := _oil(worn).size() - _oil(fresh).size()
	t.check(stains >= 1 and stains <= 4, "a few oil stains on the worn floor (%d)" % stains)
	for rect: Rect2 in _oil(worn):
		t.check(Rect2(Vector2.ZERO, SIZE).encloses(rect), "a stain lies on its floor (%s)" % rect)
	t.expect_eq(worn.get_child_count(), fresh.get_child_count(), "wear adds nothing solid")


## A lot's lines in a frame shared by its floors (`origin`, `seed`): each floor lays the part of
## them on it in its own frame.
func _check_parts(t: TestContext) -> void:
	var lines: Array[Rect2] = [Rect2(20, 100, 6, 200), Rect2(400, 100, 6, 200)]
	var left := _part(t, Vector2(2000, 1600), lines, false, Vector2.ZERO)
	var right := _part(t, Vector2(2400, 1600), lines, false, Vector2(SIZE.x, 0.0))
	t.expect_eq(_laid(left), [lines[0]] as Array, "a floor lays the line on it in its frame")
	t.expect_eq(_laid(right), [Rect2(40, 100, 6, 200)] as Array, "and none that lies off it")
	var shifted: Array[Rect2] = [Rect2(SIZE.x + 20.0, 100, 6, 200)]
	var beyond := _part(t, Vector2(2800, 1600), shifted, false, Vector2(SIZE.x, 0.0))
	t.expect_eq(_laid(beyond), [Rect2(20, 100, 6, 200)] as Array, "a floor `origin` px in")
	_check_worn_lot(t)


## A worn lot cut in two: stained 1-3 times in all, broken over both floors, the same each time.
func _check_worn_lot(t: TestContext) -> void:
	var across: Array[Rect2] = [Rect2(20, 100, 2 * SIZE.x - 40.0, 6)]
	var worn: Array[Node] = []
	var again: Array[Node] = []
	for i in 2:
		var origin := Vector2(SIZE.x * i, 0.0)
		worn.append(_part(t, Vector2(3200 + 400 * i, 1600), across, true, origin))
		again.append(_part(t, Vector2(4000 + 400 * i, 1600), across, true, origin))
	var stains := 0
	var covered := 0.0
	for floor_node in worn:
		stains += _stains(floor_node).size()
		covered += _area_of(_laid(floor_node))
	t.check(stains >= 1 and stains <= 3, "a worn lot is stained 1-3 times in all (%d)" % stains)
	t.check(covered < across[0].get_area() * 0.92, "and broken over its floors (%.0f)" % covered)
	t.expect_eq(_laid(again[1]), _laid(worn[1]), "the same lot seed wears alike")


## The worn `segments` lie on the lines, leave something of each and less than `full` px2 in all.
func _check_segments(t: TestContext, segments: Array, full: float) -> void:
	var kept := 0.0
	var lines_left := {}
	var astray := 0
	for segment: Rect2 in segments:
		kept += segment.get_area()
		var on: Array = LINES.filter(
			func(line: Rect2) -> bool: return line.grow(0.01).encloses(segment)
		)
		if on.is_empty():
			astray += 1
		else:
			lines_left[on[0]] = true
	t.expect_eq(astray, 0, "worn paint stays on its lines")
	t.expect_eq(lines_left.size(), LINES.size(), "every line keeps some paint")
	t.check(kept < full * 0.92, "worn lines are broken (%.0f of %.0f px2)" % [kept, full])


## The rects of `floor_node`'s oil decals.
func _oil(floor_node: Node) -> Array:
	var marks: Array = floor_node.find_child("StreetMarks", true, false).decals()
	return marks.filter(func(m: Array) -> bool: return m[2] == &"oil").map(
		func(m: Array) -> Rect2: return m[1]
	)


## The area of `paint`'s upward faces (px2).
func _area(paint: ArrayMesh) -> float:
	var arrays := paint.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var total := 0.0
	for i in range(0, vertices.size(), 3):
		if normals[i].dot(Vector3.UP) > 0.99:
			var across := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i])
			total += across.length() * 0.5
	return total / (RenderConfig.unit * RenderConfig.unit)


## The fresh floor: every line laid and painted white, nothing between them.
func _check_fresh(t: TestContext, mirror: MeshCarrier, floor_node: Node) -> void:
	t.expect_eq(_laid(floor_node), LINES, "laid(\"bay\") reports the lines")
	var paint := _paint(mirror, floor_node)
	if not t.require(paint != null, "the bay lines are a Paint mesh over the asphalt"):
		return
	for line in LINES:
		t.check(_painted(paint, _on(line)), "the line %s is painted" % line)
	for point in BETWEEN:
		t.check(not _painted(paint, point), "nothing is painted in the bay at %s" % point)
	var colour := _colour(paint)
	t.check(colour.get_luminance() > 0.6 and colour.s < 0.2, "the paint is white (%s)" % colour)


## A lot floor at `at` with bay `lines`.
func _lot(t: TestContext, at: Vector2, lines: Array[Rect2], worn: bool, marks_seed := 11) -> Node:
	var definition: Dictionary = GeneralCatalog.STREET["asphalt"].duplicate(true)
	definition["marks"] = {
		"seed": marks_seed, "lane": false, "edges": [], "bays": { "lines": lines, "worn": worn },
	}
	return FloorFactory.spawn(Rect2(at, SIZE), definition, "Lot", t.world)


## A floor at `at` that lies `origin` px into the lot of `lines` (lot seed 5).
func _part(t: TestContext, at: Vector2, lines: Array[Rect2], worn: bool, origin: Vector2) -> Node:
	var definition: Dictionary = GeneralCatalog.STREET["asphalt"].duplicate(true)
	definition["marks"] = {
		"seed": at.x, "lane": false, "edges": [],
		"bays": { "lines": lines, "worn": worn, "seed": 5, "origin": origin },
	}
	return FloorFactory.spawn(Rect2(at, SIZE), definition, "Lot", t.world)


## The rects `floor_node` laid as bay stains.
func _stains(floor_node: Node) -> Array:
	return floor_node.find_child("StreetMarks", true, false).laid("stain")


## The area of `rects` (px2).
func _area_of(rects: Array) -> float:
	var total := 0.0
	for rect: Rect2 in rects:
		total += rect.get_area()
	return total


## A point on `line` off its diagonals (a face is two triangles).
func _on(line: Rect2) -> Vector2:
	return line.position + line.size * Vector2(0.5, 0.3)


## The rects `floor_node`'s street marks laid as bay lines.
func _laid(floor_node: Node) -> Array:
	return floor_node.find_child("StreetMarks", true, false).laid("bay")


## The `Paint` mesh `mirror` lays over `floor_node`'s slab, or null.
func _paint(mirror: MeshCarrier, floor_node: Node) -> ArrayMesh:
	var shown := mirror.proxies_of(floor_node)
	if shown.size() != 1:
		return null
	var paint := shown[0].get_node_or_null("Paint") as MeshInstance3D
	return null if paint == null else paint.mesh as ArrayMesh


## Whether an upward face of `paint`, flat on the road, covers `point` (the floor's frame).
func _painted(paint: ArrayMesh, point: Vector2) -> bool:
	var arrays := paint.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var scale := RenderConfig.unit
	for i in range(0, vertices.size(), 3):
		var a := vertices[i] / scale
		var b := vertices[i + 1] / scale
		var c := vertices[i + 2] / scale
		if not [a, b, c].all(
			func(v: Vector3) -> bool: return absf(v.y - (MARK_LIFT - KERB)) < 0.001
		):
			continue
		if Geometry2D.point_is_inside_triangle(
			point, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)
		):
			return true
	return false


## The colour of `paint`'s first upward face.
func _colour(paint: ArrayMesh) -> Color:
	var arrays := paint.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in normals.size():
		if normals[i].dot(Vector3.UP) > 0.99:
			return colours[i]
	return Color.BLACK


# --- Slanted lines (#296) -------------------------------------------------------------------------


## A lot's slanted bay lines (`marks.bays.slants`, `[from, to]` centre lines in the lot's frame):
## laid and painted as a strip `SLANT_WIDTH` wide, clipped to the floor, a line across two floors
## split between them; worn ones are faded and broken line by line from the lot's seed.
func _check_slants(t: TestContext, mirror: MeshCarrier) -> void:
	var slant := _seg(Vector2(60, 300), Vector2(180, 100))
	var fresh := _slanted(t, Vector2(2000, 2400), [slant])
	var none := _slanted(t, Vector2(2400, 2400), [])
	await t.frames(3)
	t.expect_eq(_slants(fresh), [slant] as Array, "laid(\"slant\") reports a slanted line")
	t.expect_eq(_slants(none), [] as Array, "a lot without slants lays none")
	t.expect_eq(_laid(none), [] as Array, "and with no lines either lays no bay lines")
	_check_painted_strip(t, mirror, fresh, slant)
	await _check_slant_cut(t, mirror)
	await _check_worn_slants(t, mirror)
	await _check_worn_cut(t)
	await _check_slant_seams(t, mirror)
	await _check_slant_shapes(t, mirror)
	await _check_worn_cut_painted(t, mirror)
	await _check_slant_corner(t, mirror)


## `fresh`'s only line is a `SLANT_WIDTH` wide white strip along `slant`, nowhere else.
func _check_painted_strip(
	t: TestContext, mirror: MeshCarrier, fresh: Node, slant: PackedVector2Array
) -> void:
	var paint := _paint(mirror, fresh)
	if not t.require(paint != null, "a slanted line is a Paint mesh over the asphalt"):
		return
	var along := (slant[1] - slant[0]).normalized()
	var across := along.orthogonal()
	# Off the middle, where the strip's two triangles meet.
	var middle := slant[0].lerp(slant[1], 0.3)
	t.check(_painted(paint, middle), "the line is painted along its centre")
	t.check(_painted(paint, middle + across * 1.7), "and out to its edge")
	t.check(_painted(paint, middle - across * 1.7), "on both sides")
	t.check(not _painted(paint, middle + across * 3.0), "but no wider than its width")
	t.check(not _painted(paint, slant[1] + along * 10.0), "and not past its end")
	var area := slant[0].distance_to(slant[1]) * SLANT_WIDTH
	t.expect_near(_area(paint), area, area * 0.03, "a strip's area")
	var colour := _colour(paint)
	t.check(colour.get_luminance() > 0.6 and colour.s < 0.2, "the paint is white (%s)" % colour)


## A line crossing out of a floor is cut at its edge (and one wholly beside it is not laid); a line
## across two floors of a lot is split between them, its paint meeting at the seam.
func _check_slant_cut(t: TestContext, mirror: MeshCarrier) -> void:
	var out := _seg(Vector2(-100, 100), Vector2(200, 400))
	var beside := _seg(Vector2(400, 20), Vector2(500, 200))
	var clipped := _slanted(t, Vector2(2800, 2400), [out, beside])
	var across := _seg(Vector2(200, 50), Vector2(500, 350))
	var left := _slanted(t, Vector2(3200, 2400), [across])
	var right := _slanted(t, Vector2(3600, 2400), [across], { "origin": Vector2(SIZE.x, 0.0) })
	await t.frames(3)
	var kept := _slants(clipped)
	t.expect_eq(kept.size(), 1, "a line wholly off the floor is not laid, the other is")
	if kept.size() == 1:
		_expect_seg(t, kept[0], _seg(Vector2(0, 200), Vector2(160, 360)), "cut at the floor")
	var cut := _paint(mirror, clipped)
	if t.require(cut != null, "the clipped line is a Paint mesh"):
		t.check(_within(cut, Rect2(Vector2.ZERO, SIZE)), "its paint does not leave the floor")
		t.check(_painted(cut, Vector2(80, 280)), "and it is painted on the floor")
	t.expect_eq(_slants(left).size(), 1, "a line across two floors is laid on the left one")
	t.expect_eq(_slants(right).size(), 1, "and on the right one")
	_expect_seg(t, _slants(left)[0], _seg(Vector2(200, 50), Vector2(360, 210)), "up to the seam")
	_expect_seg(t, _slants(right)[0], _seg(Vector2(0, 210), Vector2(140, 350)), "and on from it")
	var seam_left := _paint(mirror, left)
	var seam_right := _paint(mirror, right)
	if not t.require(seam_left != null and seam_right != null, "both halves are Paint meshes"):
		return
	# Both strips reach the seam across their whole width: no notch in the paint there.
	for dy in [-1.4, 0.0, 1.4]:
		t.check(_painted(seam_left, Vector2(359.0, 209.0 + dy)), "left meets the seam (%s)" % dy)
		t.check(_painted(seam_right, Vector2(1.0, 211.0 + dy)), "right meets the seam (%s)" % dy)
	t.check(_within(seam_right, Rect2(Vector2.ZERO, SIZE)), "the right strip stays on its floor")


## Worn slanted lines: broken line by line, alike for a seed, each keeping some paint, and faded.
func _check_worn_slants(t: TestContext, mirror: MeshCarrier) -> void:
	var lines: Array = [
		_seg(Vector2(30, 330), Vector2(130, 40)),
		_seg(Vector2(160, 330), Vector2(260, 40)),
		_seg(Vector2(290, 330), Vector2(350, 40)),
	]
	var worn := _slanted(t, Vector2(2000, 3200), lines, { "worn": true })
	var twin := _slanted(t, Vector2(2400, 3200), lines, { "worn": true })
	var reseeded := _slanted(t, Vector2(2800, 3200), lines, { "worn": true, "seed": 12 })
	var plain := _slanted(t, Vector2(3200, 3200), lines)
	await t.frames(3)
	t.expect_eq(_slants(twin), _slants(worn), "the same seed wears the slanted paint the same way")
	t.check(_slants(reseeded) != _slants(worn), "another seed wears it another way")
	var full := _length_of(lines)
	var kept := _length_of(_slants(worn))
	t.check(
		kept < full * 0.92 and kept > full * 0.3,
		"worn lines are broken (%.0f of %.0f)" % [kept, full],
	)
	for piece: PackedVector2Array in _slants(worn):
		var on := lines.any(func(line: PackedVector2Array) -> bool: return _along(piece, line))
		t.check(on, "a worn piece stays on its line (%s)" % piece)
	for line: PackedVector2Array in lines:
		var left := _slants(worn).any(
			func(piece: PackedVector2Array) -> bool: return _along(piece, line)
		)
		t.check(left, "every line keeps some paint (%s)" % line)
	t.expect_eq(_slants(plain), lines, "fresh slanted lines are laid whole")
	t.check(_stains(worn).size() >= 1, "a worn lot of slants is stained")
	t.expect_eq(_stains(plain).size(), 0, "a fresh one is not")
	_check_worn_paint(t, mirror, worn, plain)


## `worn`'s paint is its pieces, fainter than `plain`'s whole lines but showing on the asphalt.
func _check_worn_paint(t: TestContext, mirror: MeshCarrier, worn: Node, plain: Node) -> void:
	var worn_paint := _paint(mirror, worn)
	var plain_paint := _paint(mirror, plain)
	if not t.require(worn_paint != null and plain_paint != null, "worn and fresh slants are Paint"):
		return
	var faded := _colour(worn_paint).get_luminance()
	var ground := Color(0.24, 0.21, 0.17).srgb_to_linear().get_luminance()
	t.check(
		faded < _colour(plain_paint).get_luminance() * 0.7 and faded > ground * 1.5,
		"worn slanted paint is faded but shows (%.2f)" % faded,
	)
	var area := _length_of(_slants(worn)) * SLANT_WIDTH
	t.expect_near(_area(worn_paint), area, area * 0.05, "worn paint is its pieces")


## One worn line across a lot cut at 360, and the same lot as one floor: the same paint in all,
## stained the same, whichever floor holds what.
func _check_worn_cut(t: TestContext) -> void:
	var lines: Array = [_seg(Vector2(20, 330), Vector2(680, 30))]
	var halves: Array[Node] = []
	var again: Array[Node] = []
	for i in 2:
		var opts := { "worn": true, "origin": Vector2(SIZE.x * i, 0.0) }
		halves.append(_slanted(t, Vector2(3000 + 400 * i, 4000), lines, opts))
		again.append(_slanted(t, Vector2(4000 + 400 * i, 4000), lines, opts))
	var whole := { "worn": true, "size": Vector2(2.0 * SIZE.x, SIZE.y) }
	var one := _slanted(t, Vector2(2000, 4000), lines, whole)
	await t.frames(3)
	var total := _length_of(_slants(one))
	var parts := _length_of(_slants(halves[0])) + _length_of(_slants(halves[1]))
	t.check(total < _length_of(lines) * 0.92, "a worn line is broken on one floor (%.0f)" % total)
	t.expect_near(parts, total, 0.5, "a lot cut in two floors is worn as one")
	t.expect_eq(_slants(again[1]), _slants(halves[1]), "the same lot seed wears alike")
	var stains := _stains(halves[0]).size() + _stains(halves[1]).size()
	t.expect_eq(stains, _stains(one).size(), "and is stained alike however it is cut")


## One worn line across the seam of two floors in a lot far from the frame's origin (world-scale
## coordinates), and the same lot as one floor: the paint of the two halves is all of the one
## floor's, in px2, so the wear breaks the line alike and the seam loses none; each half keeps some.
func _check_worn_cut_painted(t: TestContext, mirror: MeshCarrier) -> void:
	var origin := Vector2(7013.37, 9021.11)
	var line := _seg(origin + Vector2(17.3, 309.3), origin + Vector2(687.5, 14.6))
	var at := Vector2(2000, 11_000)
	var left := _slanted(t, at, [line], { "worn": true, "origin": origin })
	var right := _slanted(
		t, at + Vector2(400, 0), [line], { "worn": true, "origin": origin + Vector2(SIZE.x, 0.0) }
	)
	var whole := { "worn": true, "origin": origin, "size": Vector2(2.0 * SIZE.x, SIZE.y) }
	var one := _slanted(t, at + Vector2(0, 400), [line], whole)
	await t.frames(3)
	var full := line[0].distance_to(line[1]) * SLANT_WIDTH
	var painted := _area_on(mirror, one)
	t.check(
		painted > 0.3 * full and painted < 0.92 * full,
		"the worn line is broken on one floor (%.0f of %.0f px2)" % [painted, full],
	)
	t.check(_area_on(mirror, left) > 0.0 and _area_on(mirror, right) > 0.0, "each half keeps paint")
	t.expect_near(
		_area_on(mirror, left) + _area_on(mirror, right),
		painted,
		0.5,
		"the two halves of a worn line paint what the one floor does",
	)


## A slanted line through the corner four floors of a lot share (world-scale coordinates): the four
## floors paint all of it, `width * length` px2, none lost where they meet, and each has some.
func _check_slant_corner(t: TestContext, mirror: MeshCarrier) -> void:
	var origin := Vector2(7013.37, 9021.11)
	var corner := origin + SIZE
	var line := _seg(corner + Vector2(-100.0, -40.0), corner + Vector2(100.0, 40.0))
	var floors: Array[Node] = []
	for i in 4:
		var step := Vector2(i % 2, floori(i / 2.0))
		var at := Vector2(3200, 11_000) + step * 400.0
		floors.append(_slanted(t, at, [line], { "origin": origin + step * SIZE }))
	await t.frames(3)
	var total := 0.0
	for each in floors:
		total += _area_on(mirror, each)
		t.check(_area_on(mirror, each) > 0.0, "%s holds some of the line" % each.name)
	t.expect_near(
		total,
		line[0].distance_to(line[1]) * SLANT_WIDTH,
		0.5,
		"a line through a corner of four floors is painted whole",
	)


## A lot whose lines are far from its floors' own frame (world-scale coordinates): every slanted
## line across the seam of two floors is painted whole, in all `width * length` px2, with no notch
## at the seam, and the sliver of a line just off a floor still shows on it.
func _check_slant_seams(t: TestContext, mirror: MeshCarrier) -> void:
	var pairs: Array = []
	for i in 24:
		var line := _seg(
			Vector2(7023.31 + 7.13 * i, 9031.19 + 3.31 * i),
			Vector2(7690.77 - 5.9 * i, 9340.43 - 2.7 * i),
		)
		var at := Vector2(2000 + 800 * (i % 4), 7600 + 400 * floori(i / 4.0))
		pairs.append([
			line,
			_slanted(t, at, [line], { "origin": Vector2(7013.37, 9021.11) }),
			_slanted(t, at + Vector2(400, 0), [line], { "origin": Vector2(7373.37, 9021.11) }),
		])
	# A vertical line 1 px off the seam: 1 px of its strip is on the left floor, 3 px on the right.
	var near := _seg(Vector2(361, 40), Vector2(361, 300))
	var one := _slanted(t, Vector2(2000, 6000), [near])
	var two := _slanted(t, Vector2(2400, 6000), [near], { "origin": Vector2(SIZE.x, 0.0) })
	await t.frames(3)
	for pair: Array in pairs:
		_expect_whole(t, mirror, pair[0], pair[1], pair[2])
	t.expect_eq(_slants(one), [] as Array, "a line off the floor by 1 px is not laid on it")
	t.expect_near(_area_on(mirror, one), 260.0, 0.3, "but its strip's sliver is painted")
	t.expect_near(_area_on(mirror, two), 780.0, 0.3, "and the rest is on the next floor")


## `line`'s paint on the floors `left` and `right` of its seam is all of it: `width * length` px2.
func _expect_whole(
	t: TestContext, mirror: MeshCarrier, line: PackedVector2Array, left: Node, right: Node
) -> void:
	var total := _area_on(mirror, left) + _area_on(mirror, right)
	var want := line[0].distance_to(line[1]) * SLANT_WIDTH
	t.expect_near(
		total,
		want,
		0.3,
		"the line from %s is painted whole between its floors" % line[0],
	)


## Slants running right to left and upward, ending on a floor's edge or corner, and along a seam:
## laid the way round they were given, and painted whole between the floors that hold them.
func _check_slant_shapes(t: TestContext, mirror: MeshCarrier) -> void:
	var lines := [
		_seg(Vector2(500, 350), Vector2(200, 50)),
		_seg(Vector2(100, 100), Vector2(360, 100)),
		_seg(Vector2(200, 200), Vector2(360, 360)),
		_seg(Vector2(360, 40), Vector2(360, 300)),
	]
	var floors: Array[Array] = []
	for i in 4:
		var at := Vector2(2000 + 800 * i, 6400)
		floors.append([
			_slanted(t, at, [lines[i]]),
			_slanted(t, at + Vector2(400, 0), [lines[i]], { "origin": Vector2(SIZE.x, 0.0) }),
		])
	await t.frames(3)
	_expect_seg(t, _slants(floors[0][0])[0], _seg(Vector2(360, 210), Vector2(200, 50)), "upward")
	_expect_seg(t, _slants(floors[0][1])[0], _seg(Vector2(140, 350), Vector2(0, 210)), "and on")
	for i in [1, 2]:
		t.expect_eq(
			_slants(floors[i][0]),
			[lines[i]] as Array,
			"a line ending on an edge or corner",
		)
		t.expect_eq(_slants(floors[i][1]), [] as Array, "is not laid on the floor it only touches")
	t.expect_eq(_slants(floors[3][0]).size(), 1, "a line along the seam is laid on the left floor")
	t.expect_eq(_slants(floors[3][1]).size(), 1, "and on the right one")
	for i in [0, 1, 3]:
		_expect_whole(t, mirror, lines[i], floors[i][0], floors[i][1])
	# A line ending on the corner: its strip's end is cut by the diagonal floor, 2 px2 of it.
	var corner := _area_on(mirror, floors[2][0]) + _area_on(mirror, floors[2][1])
	t.expect_near(
		corner,
		226.274 * SLANT_WIDTH - 2.0,
		0.3,
		"a corner line is painted on its two floors",
	)
	t.expect_near(_area_on(mirror, floors[3][0]), 520.0, 0.3, "half of a seam line is on each")
	await _check_slant_width(t, mirror)


## The paint's width is the lot's own (`marks.bays.width`), `ObjectArtBayConfig.slant_width` when
## it gives none; two widths are two meshes.
func _check_slant_width(t: TestContext, mirror: MeshCarrier) -> void:
	var line := _seg(Vector2(60, 300), Vector2(180, 100))
	var plain := _slanted(t, Vector2(2000, 6800), [line])
	var wide := _slanted(t, Vector2(2400, 6800), [line], { "width": 6.0 })
	var narrow := _slanted(t, Vector2(2800, 6800), [line], { "width": 2.5 })
	await t.frames(3)
	var length := line[0].distance_to(line[1])
	t.expect_near(_area_on(mirror, plain), length * SLANT_WIDTH, 0.5, "no width: the default")
	t.expect_near(_area_on(mirror, wide), length * 6.0, 0.5, "the lot's width is painted")
	t.expect_near(_area_on(mirror, narrow), length * 2.5, 0.5, "whatever it is")
	var middle := line[0].lerp(line[1], 0.3)
	var across := (line[1] - line[0]).normalized().orthogonal()
	var paint := _paint(mirror, wide)
	if t.require(paint != null, "a wide line is a Paint mesh"):
		t.check(_painted(paint, middle + across * 2.7), "the wide strip is painted out to its edge")
		t.check(not _painted(paint, middle + across * 3.4), "and no further")


## The area of `floor_node`'s paint (0: none).
func _area_on(mirror: MeshCarrier, floor_node: Node) -> float:
	var paint := _paint(mirror, floor_node)
	return 0.0 if paint == null else _area(paint)


## `[from, to]` as a `PackedVector2Array`.
func _seg(from: Vector2, to: Vector2) -> PackedVector2Array:
	return PackedVector2Array([from, to])


## A lot floor at `at` whose bays have no straight lines and the slanted `slants`. `opts`: `worn`,
## `origin` (px into the lot, default none), `size` (default `SIZE`), the lot's `seed` (5) and
## `width` (none: the lot gives none).
func _slanted(t: TestContext, at: Vector2, slants: Array, opts := {}) -> Node:
	var definition: Dictionary = GeneralCatalog.STREET["asphalt"].duplicate(true)
	var lines: Array[Rect2] = []
	definition["marks"] = {
		"seed": at.x, "lane": false, "edges": [],
		"bays": {
			"lines": lines,
			"slants": slants,
			"worn": opts.get("worn", false),
			"seed": opts.get("seed", 5),
			"origin": opts.get("origin", Vector2.ZERO),
		},
	}
	if opts.has("width"):
		definition["marks"]["bays"]["width"] = opts["width"]
	return FloorFactory.spawn(Rect2(at, opts.get("size", SIZE)), definition, "Lot", t.world)


## The slanted segments `floor_node` laid.
func _slants(floor_node: Node) -> Array:
	return floor_node.find_child("StreetMarks", true, false).laid("slant")


## The summed length of `segments`.
func _length_of(segments: Array) -> float:
	var total := 0.0
	for segment: PackedVector2Array in segments:
		total += segment[0].distance_to(segment[1])
	return total


## `got` is `want` to a tenth of a px.
func _expect_seg(
	t: TestContext, got: PackedVector2Array, want: PackedVector2Array, label: String
) -> void:
	var near := got.size() == 2
	near = near and got[0].distance_to(want[0]) < 0.1 and got[1].distance_to(want[1]) < 0.1
	t.check(near, "%s (%s, wanted %s)" % [label, got, want])


## Whether `piece` lies along `line`, between its ends.
func _along(piece: PackedVector2Array, line: PackedVector2Array) -> bool:
	for point in piece:
		var nearest := Geometry2D.get_closest_point_to_segment(point, line[0], line[1])
		if nearest.distance_to(point) > 0.05:
			return false
	return true


## Whether every upward face of `paint` lies within `bounds` (px).
func _within(paint: ArrayMesh, bounds: Rect2) -> bool:
	var vertices: PackedVector3Array = paint.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		var at := Vector2(vertex.x, vertex.z) / RenderConfig.unit
		if not bounds.grow(0.01).has_point(at):
			return false
	return true
