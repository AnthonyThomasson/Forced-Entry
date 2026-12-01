class_name NavBands extends RefCounted
## Navigation domain: a big floor baked as bands, side by side on worker threads. The voxel
## baker's cost grows with the floor's area (its distance field and watershed run over every
## cell) and it is one thread's work, so a district's planning bake (and each avoid map's: the
## same floor) took 140 to 200 ms. A floor over `BAND_AREA` is cut across its length (the plan's
## y) into bands of about that area, on whole cells of the bake's grid; each is baked by the baker
## and merged (`NavMerge`) on a thread of its own and `join` welds them into the one mesh a bake
## makes. A band's cells are the same cells the whole floor's bake decides (a cell is walkable
## where the floor stands and no obstruction's centre does, whichever band it is in), so the
## mesh is the same floor; only the baker's cut of it into regions differs, near a seam.
##
## The welding: two bands meet on a line of the grid, and a polygon edge on it of one band holds
## the vertices that band's contour has there, the other band's another set. The server joins
## two polygons by an edge both hold, so each seam edge is split at every vertex either band has
## on that line (`join`): the two sides then hold the same edges where both are walkable, and the
## map needs no edge-connection pass (`NavSource.tune_map`). Test:
## `navigation/bands_weld_the_floor`.

## A floor larger than this (px squared) is baked in bands of about this area. A district's floor
## is 10 to 17 million, a house's and the planning ring's under 3.
const BAND_AREA := 6.0e6
## The most bands one floor is cut into.
const MAX_BANDS := 4
## How near (px) to a seam's line a vertex lies to be on it.
const ON_SEAM := 0.01

## How many banded bakes are going on and how many helper threads they have (`_borrow`), and the
## lock that guards the counts.
static var _going := 0
static var _helping := 0
static var _lock := Mutex.new()


## How many bands the bake of `box` is made in: 1 for a floor of `BAND_AREA` or under.
static func count_for(box: AABB) -> int:
	return clampi(ceili(box.size.x * box.size.z / BAND_AREA), 1, MAX_BANDS)


## The lines (plan y) `box` is cut at into `count` bands: `count + 1` of them, the first and last
## the box's own, the others on whole cells (`NavSource.CELL_SIZE`) from the first.
static func lines_of(box: AABB, count: int) -> PackedFloat64Array:
	var lines := PackedFloat64Array()
	for i in count:
		lines.append(box.position.z + snappedf(box.size.z * i / count, NavSource.CELL_SIZE))
	lines.append(box.position.z + box.size.z)
	return lines


## `box` baked in `count` bands: each band's box is given to `bake_one` (it returns `{ vertices,
## polygons }`, a band's mesh: vertices on the plan and merged polygons) and the bands are
## welded (`join`). The calling thread takes bands one after another, and so do helper threads
## of their own, as many as the baking threads' budget leaves (`_borrow`): a bake with no helper
## to be had makes every band itself, which is the bake it was without bands. So it never waits
## for a thread that is not coming, as it would for a pool task (a normal one waits behind the few
## places `NavTurns` counts, and a bake already holds one of those; a high-priority one starves
## the steering tiles' tasks).
static func bake(box: AABB, count: int, bake_one: Callable) -> Dictionary:
	var lines := lines_of(box, count)
	var parts: Array = []
	parts.resize(count)
	var cursor := [0]
	var lock := Mutex.new()
	var work := func() -> void:
		while true:
			lock.lock()
			var i: int = cursor[0]
			cursor[0] += 1
			lock.unlock()
			if i >= count:
				return
			var made: Dictionary = bake_one.call(AABB(
				Vector3(box.position.x, box.position.y, lines[i]),
				Vector3(box.size.x, box.size.y, lines[i + 1] - lines[i]),
			))
			lock.lock()
			parts[i] = made
			lock.unlock()
	var helpers: Array[Thread] = []
	for k in _borrow(count - 1):
		var helper := Thread.new()
		helper.start(work, Thread.PRIORITY_LOW)
		helpers.append(helper)
	work.call()
	for helper in helpers:
		helper.wait_to_finish()
	_give_back(helpers.size())
	return join(parts, lines)


## This bake is going on, and how many helper threads (of `wanted`) it may start: the baking
## threads (the bakes going on, this one too, and their helpers) are at most
## `NavBakeConfig.band_threads`, so a game bakes on few more threads than it did without bands: a
## bake that starts alone has a helper, and bakes that crowd have none.
static func _borrow(wanted: int) -> int:
	_lock.lock()
	_going += 1
	var granted := clampi(NavBakeConfig.band_threads - _going - _helping, 0, wanted)
	_helping += granted
	_lock.unlock()
	return granted


## This bake is over, and its `helping` helper threads are done (`_borrow`).
static func _give_back(helping: int) -> void:
	_lock.lock()
	_going -= 1
	_helping -= helping
	_lock.unlock()


## The bands' meshes (`parts`, in band order, cut at `lines`) as one: vertices concatenated, the
## ones of two bands on a seam made one, and every polygon edge on a seam split at all the
## vertices that seam has (a polygon so changed is turned to where the server's fan wants it,
## `NavMerge.fan_first`). `{ vertices, polygons }`.
static func join(parts: Array, lines: PackedFloat64Array) -> Dictionary:
	var pooled := _pooled(parts, lines)
	var vertices := PackedVector2Array(pooled["vertices"])
	var seam_of := PackedInt32Array(pooled["seam_of"])
	var cuts := _cuts(pooled["seam_x"])
	var polygons: Array[PackedInt32Array] = []
	for ring: PackedInt32Array in pooled["rings"]:
		var split := _split(vertices, seam_of, pooled["seen"], cuts, ring)
		polygons.append_array(_capped(vertices, seam_of, split))
	return { "vertices": vertices, "polygons": polygons }


## The bands' vertices and rings (`join`) in one pool, plain arrays that `_pool_vertex` grows:
## `vertices`, `rings` (indexes into it), `seam_of` (the seam each vertex lies on, -1 for none),
## `seen` (the seam vertices' indexes by position, a vertex on a seam of two bands kept once) and
## `seam_x` (per seam, its vertices' coordinates along it).
static func _pooled(parts: Array, lines: PackedFloat64Array) -> Dictionary:
	var pool := { "vertices": [], "seam_of": [], "seen": {}, "rings": [], "seam_x": [] }
	for i in lines.size():
		pool["seam_x"].append([])
	for part: Dictionary in parts:
		var renumber := PackedInt32Array()
		for v: Vector2 in part["vertices"]:
			renumber.append(_pool_vertex(pool, lines, v))
		for ring: PackedInt32Array in part["polygons"]:
			var mapped := PackedInt32Array()
			for index in ring:
				mapped.append(renumber[index])
			pool["rings"].append(mapped)
	return pool


## The index of vertex `v` in `pool` (`_pooled`), added unless it lies on a seam where an earlier
## band's vertex is (a vertex on a seam is put on its line exactly).
static func _pool_vertex(pool: Dictionary, lines: PackedFloat64Array, v: Vector2) -> int:
	var seam := _seam_at(lines, v.y)
	if seam >= 0:
		v.y = lines[seam]
		if pool["seen"].has(v):
			return pool["seen"][v]
	var index: int = pool["vertices"].size()
	pool["vertices"].append(v)
	pool["seam_of"].append(seam)
	if seam >= 0:
		pool["seen"][v] = index
		pool["seam_x"][seam].append(v.x)
	return index


## Each seam's vertex coordinates along it, sorted and without repeats.
static func _cuts(seam_x: Array) -> Array[PackedFloat64Array]:
	var cuts: Array[PackedFloat64Array] = []
	for xs: Array in seam_x:
		var sorted := xs.duplicate()
		sorted.sort()
		var unique := PackedFloat64Array()
		for x: float in sorted:
			if unique.is_empty() or x != unique[unique.size() - 1]:
				unique.append(x)
		cuts.append(unique)
	return cuts


## The seam `y` lies on (`ON_SEAM` of one of the inner `lines`), -1 for none (the box's own first
## and last lines are no seam).
static func _seam_at(lines: PackedFloat64Array, y: float) -> int:
	for i in range(1, lines.size() - 1):
		if absf(y - lines[i]) <= ON_SEAM:
			return i
	return -1


## `ring` as it is when it has no more than `NavMerge.MAX_CORNERS` vertices, else convex pieces of
## it that have: each is the vertex farthest from the seam it lies on and a run of the others, so
## none is flat. (A seam edge split at many vertices is what makes a ring so long.)
static func _capped(
	vertices: PackedVector2Array,
	seam_of: PackedInt32Array,
	ring: PackedInt32Array,
) -> Array[PackedInt32Array]:
	var pieces: Array[PackedInt32Array] = []
	if ring.size() <= NavMerge.MAX_CORNERS:
		pieces.append(ring)
		return pieces
	var line := 0.0
	for index in ring:
		if seam_of[index] >= 0:
			line = vertices[index].y
	var apex := 0
	for i in ring.size():
		if absf(vertices[ring[i]].y - line) > absf(vertices[ring[apex]].y - line):
			apex = i
	var turned := ring.slice(apex) + ring.slice(0, apex)
	var from := 1
	while from < turned.size() - 1:
		var to := mini(from + NavMerge.MAX_CORNERS - 2, turned.size() - 1)
		var piece := PackedInt32Array([turned[0]])
		piece.append_array(turned.slice(from, to + 1))
		pieces.append(NavMerge.fan_first(vertices, piece))
		from = to
	return pieces


## `ring` with the seam vertices in `cuts` inserted into each of its edges that lies on a seam,
## else `ring` itself. `seen` holds the seam vertices' indexes (by position).
static func _split(
	vertices: PackedVector2Array,
	seam_of: PackedInt32Array,
	seen: Dictionary,
	cuts: Array[PackedFloat64Array],
	ring: PackedInt32Array,
) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		out.append(a)
		if seam_of[a] >= 0 and seam_of[a] == seam_of[b]:
			out.append_array(_between(vertices, seen, cuts[seam_of[a]], a, b))
	if out.size() == n:
		return ring
	return NavMerge.fan_first(vertices, out)


## The indexes of the seam vertices in `xs` strictly between vertices `a` and `b` (both on that
## seam), in the order from `a` to `b`.
static func _between(
	vertices: PackedVector2Array,
	seen: Dictionary,
	xs: PackedFloat64Array,
	a: int,
	b: int,
) -> PackedInt32Array:
	var y := vertices[a].y
	var low := minf(vertices[a].x, vertices[b].x)
	var high := maxf(vertices[a].x, vertices[b].x)
	var found := PackedInt32Array()
	for x in xs:
		if x > low and x < high:
			found.append(seen[Vector2(x, y)])
	if vertices[a].x > vertices[b].x:
		found.reverse()
	return found
