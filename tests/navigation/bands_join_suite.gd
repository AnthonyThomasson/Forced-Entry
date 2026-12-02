extends UnitSuite
## Native unit suite (pure logic) for `NavBands.join`, the weld of two bands' meshes along their
## seam: a band's polygon whose seam edge the other band has vertices on is cut at them, and a
## polygon so grown (13 corners, or a rectangle with straight runs of vertices on two sides, which
## the server's fan from any first vertex loses part of) is cut into convex pieces the server can
## take whole. Real districts reach both (`navigation/bands_weld_the_floor` and its seeds); here
## they are made on purpose. The expected values are read off the drawn shapes: band 0 is the
## rectangle 100 by 10 over y 0 to 10, band 1 `SLICES` quads of 100 / SLICES by 10 over y 10 to 20.

const SEAM := 10.0
const WIDTH := 100.0
## The most corners a polygon of the mesh has (`NavMerge.MAX_CORNERS`, the spec's 12).
const MOST := 12


## Band 0's one polygon, `below` the vertices on its bottom side (y 0) besides its corners (x
## values), and band 1's `slices` quads side by side: `{ vertices, polygons }` of each, as `join`
## takes them. The lines are y 0, 10, 20.
func _parts(below: Array, slices: int) -> Array:
	var low := PackedVector2Array()
	var ring := PackedInt32Array()
	var xs: Array = [0.0] + below + [WIDTH]
	for x: float in xs:
		low.append(Vector2(x, 0.0))
		ring.append(low.size() - 1)
	low.append(Vector2(WIDTH, SEAM))
	ring.append(low.size() - 1)
	low.append(Vector2(0.0, SEAM))
	ring.append(low.size() - 1)
	var high := PackedVector2Array()
	var quads: Array[PackedInt32Array] = []
	for i in slices + 1:
		high.append(Vector2(WIDTH * i / slices, SEAM))
		high.append(Vector2(WIDTH * i / slices, 2.0 * SEAM))
	for i in slices:
		quads.append(PackedInt32Array([2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1]))
	var polygons: Array[PackedInt32Array] = [ring]
	return [
		{ "vertices": low, "polygons": polygons },
		{ "vertices": high, "polygons": quads },
	]


## The area of the polygons of `mesh` (`join`'s answer) whose vertices all lie under y = `top`.
func _area_below(mesh: Dictionary, top: float) -> float:
	var vertices: PackedVector2Array = mesh["vertices"]
	var total := 0.0
	for ring: PackedInt32Array in mesh["polygons"]:
		var twice := 0.0
		var below := true
		for k in ring.size():
			twice += vertices[ring[k]].cross(vertices[ring[(k + 1) % ring.size()]])
			below = below and vertices[ring[k]].y <= top + 0.001
		if below:
			total += absf(twice) * 0.5
	return total


## How many times each directed edge along the seam (y = `SEAM`) is held by the polygons of `mesh`:
## `{ "from x,to x": count }`.
func _seam_edges(mesh: Dictionary) -> Dictionary:
	var vertices: PackedVector2Array = mesh["vertices"]
	var out := {}
	for ring: PackedInt32Array in mesh["polygons"]:
		for k in ring.size():
			var p := vertices[ring[k]]
			var q := vertices[ring[(k + 1) % ring.size()]]
			if absf(p.y - SEAM) < 0.001 and absf(q.y - SEAM) < 0.001:
				var key := "%s,%s" % [p.x, q.x]
				out[key] = out.get(key, 0) + 1
	return out


## Every polygon of `mesh` has at most `MOST` corners and a start the server's fan can take.
func _assert_takeable(mesh: Dictionary) -> void:
	var vertices: PackedVector2Array = mesh["vertices"]
	for ring: PackedInt32Array in mesh["polygons"]:
		assert_int(ring.size()).override_failure_message(
			"a polygon of %d corners" % ring.size()
		).is_less_equal(MOST)
		var fans := ring.size() == 3 or NavMerge.fan_start(vertices, ring) >= 0
		assert_bool(fans).override_failure_message(
			"a polygon with no start for the server's fan: %s" % [ring]
		).is_true()


## The edges a seam holds on its two sides pair up: each edge of band 0's pieces along it has its
## reverse among band 1's quads, and no other.
func _assert_welded(mesh: Dictionary, slices: int) -> void:
	var edges := _seam_edges(mesh)
	for i in slices:
		var a := WIDTH * i / slices
		var b := WIDTH * (i + 1) / slices
		assert_int(edges.get("%s,%s" % [a, b], 0)).override_failure_message(
			"the seam stretch %s to %s is held %d times one way" % [
				a,
				b,
				edges.get("%s,%s" % [a, b], 0),
			]
		).is_equal(1)
		assert_int(edges.get("%s,%s" % [b, a], 0)).override_failure_message(
			"the seam stretch %s to %s is held %d times the other" % [
				a,
				b,
				edges.get("%s,%s" % [b, a], 0),
			]
		).is_equal(1)


func test_a_ring_grown_past_the_most_corners_is_cut_into_pieces() -> void:
	var slices := 10
	var mesh := NavBands.join(_parts([], slices), PackedFloat64Array([0.0, SEAM, 2.0 * SEAM]))
	# band 0's rectangle has 4 corners and 9 vertices come onto its seam side: 13.
	assert_int(mesh["polygons"].size()).is_greater(slices + 1)
	_assert_takeable(mesh)
	_assert_welded(mesh, slices)
	assert_float(_area_below(mesh, SEAM)).is_equal_approx(WIDTH * SEAM, 0.01)


func test_a_rectangle_with_straight_runs_on_two_sides_is_cut_so_the_fan_takes_it() -> void:
	var slices := 4
	var mesh := NavBands.join(
		_parts([30.0, 60.0], slices),
		PackedFloat64Array([0.0, SEAM, 2.0 * SEAM]),
	)
	# 7 corners and vertices all along both long sides: no start has two real corners beside it.
	_assert_takeable(mesh)
	_assert_welded(mesh, slices)
	assert_float(_area_below(mesh, SEAM)).is_equal_approx(WIDTH * SEAM, 0.01)
	assert_int(mesh["polygons"].size()).is_greater(slices + 1)


func test_a_ring_the_seam_does_not_touch_is_left_as_it_is() -> void:
	var parts := _parts([], 1)
	var mesh := NavBands.join(parts, PackedFloat64Array([0.0, SEAM, 2.0 * SEAM]))
	# one slice as wide as the rectangle: its seam edge needs no vertex, so no polygon is cut.
	assert_int(mesh["polygons"].size()).is_equal(2)
