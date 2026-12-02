extends GameTest
## A parking lot's bay lines (#295, interface 2): a street floor built through `FloorFactory` whose
## `marks.bays` (`{ lines, worn }`, the line rects in the floor's own frame) says where they lie.
## They are painted white and flat on the asphalt by the street's mesh, and the floor's
## `StreetMarks.laid("bay")` says where. Worn paint is faded and broken, with oil stains in the
## bays, all seeded by `marks.seed`; nothing solid. Expected numbers are the spec's, not read back
## from the holders.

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
