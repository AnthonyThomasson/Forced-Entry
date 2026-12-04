class_name NavBands extends RefCounted
## Navigation domain: a big floor baked as bands, side by side on worker threads. The voxel
## baker's cost grows with the floor's area (its distance field and watershed run over every
## cell) and it is one thread's work. A floor over `BAND_AREA` is cut across its length (the
## plan's y) into bands of about that area, on whole cells of the bake's grid; each is baked by the
## baker and merged (`NavMerge`) on one of the bake's threads (its own and its helpers: a band
## each, or several one after another when the bands outnumber the threads) and `join` welds them
## into the one mesh a bake makes. A band's cells are the same cells the whole floor's bake
## decides (a cell is walkable where the floor stands and no obstruction's centre does, whichever
## band it is in), so the mesh is the same floor; only the baker's cut of it into regions differs,
## near a seam.
##
## The welding: two bands meet on a line of the grid, and a polygon edge on it of one band holds
## the vertices that band's contour has there, the other band's another set. The server joins
## two polygons by an edge both hold, so each seam edge is split at every vertex either band has
## on that line (`join`): the two sides then hold the same edges where both are walkable, and the
## map needs no edge-connection pass (`NavSource.tune_map`). Test:
## `navigation/bands_weld_the_floor`.

## A floor larger than this (px squared) is baked in bands of about this area. A district's floor
## is 15.8 to 35.6 million px squared (12.8 to 26.0 without curbside parking), over seeds 1-200 of
## the seed-picked plan; a house's and the planning ring's are under 3 million.
const BAND_AREA := 6.0e6
## The most bands one floor is cut into.
const MAX_BANDS := 4
## A bake of bands takes at most one thread for every this many of the machine's processors: the
## rest are the main thread's, the other bakes' and the engine's.
const PROCESSORS_PER_THREAD := 3
## How near (px) to a seam's line a vertex lies to be on it.
const ON_SEAM := 0.01

## How many bands are being baked at this moment (`bake`'s threads, every banded bake's together),
## the most there have been at once since `most_at_once` was last set to 0 (`reset_counts`, or a
## test's own override; a test or a guard reads it), and the lock that guards both.
static var most_at_once := 0
static var _baking := 0
static var _gauge := Mutex.new()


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
## welded (`join`). The calling thread takes bands one after another, and so do the bake's own
## helper threads, as many of the `helpers` it wants as `helpers_for` gives this machine: threads
## of the game's own and not pool tasks, which would wait behind the few places `NavTurns` counts
## (a bake already holds one of those) or, as high-priority ones, starve the steering tiles' tasks.
static func bake(box: AABB, count: int, helpers: int, bake_one: Callable) -> Dictionary:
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
			_band_begins()
			var made: Dictionary = bake_one.call(AABB(
				Vector3(box.position.x, box.position.y, lines[i]),
				Vector3(box.size.x, box.size.y, lines[i + 1] - lines[i]),
			))
			_band_ends()
			lock.lock()
			parts[i] = made
			lock.unlock()
	var threads: Array[Thread] = []
	for k in helpers_for(helpers, count, OS.get_processor_count()):
		var helper := Thread.new()
		helper.start(work, Thread.PRIORITY_LOW)
		threads.append(helper)
	work.call()
	for helper in threads:
		helper.wait_to_finish()
	return join(parts, lines)


## The helper threads a bake of `bands` bands that wants `wanted` of them has on a machine of
## `processors` threads: no more than the bands leave beside the bake's own thread, and no more
## than make its threads one for every `PROCESSORS_PER_THREAD` processors, though a bake that
## wants a helper has one on any machine. Test: `navigation/band_helpers_suite`.
static func helpers_for(wanted: int, bands: int, processors: int) -> int:
	var spare := maxi(floori(processors / float(PROCESSORS_PER_THREAD)) - 1, 1)
	return clampi(mini(wanted, spare), 0, bands - 1)


## Set `most_at_once` back to 0. A band's bake registers it with the `StaticLedger`.
static func reset_counts() -> void:
	_gauge.lock()
	most_at_once = 0
	_gauge.unlock()


## A band's bake begins on this thread: one more band is being baked.
static func _band_begins() -> void:
	StaticLedger.on_restore(reset_counts)
	_gauge.lock()
	_baking += 1
	most_at_once = maxi(most_at_once, _baking)
	_gauge.unlock()


## A band's bake is over on this thread.
static func _band_ends() -> void:
	_gauge.lock()
	_baking -= 1
	_gauge.unlock()


## The bands' meshes (`parts`, in band order, cut at `lines`) as one: vertices concatenated, the
## ones of two bands on a seam made one, and every polygon edge on a seam split at all the
## vertices that seam has (a polygon so changed is cut into pieces the server's fan takes whole,
## `_pieces`). `{ vertices, polygons }`.
static func join(parts: Array, lines: PackedFloat64Array) -> Dictionary:
	var pooled := _pooled(parts, lines)
	var vertices := PackedVector2Array(pooled["vertices"])
	var seam_of := PackedInt32Array(pooled["seam_of"])
	var cuts := _cuts(pooled["seam_x"])
	var polygons: Array[PackedInt32Array] = []
	for ring: PackedInt32Array in pooled["rings"]:
		var split := _split(vertices, seam_of, pooled["seen"], cuts, ring)
		if split.size() == ring.size():
			polygons.append(ring)
		else:
			polygons.append_array(_pieces(vertices, split))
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


## `ring` as it is (turned to where the server's fan wants it: `NavMerge.fan_first`) when it has no
## more than `NavMerge.MAX_CORNERS` vertices and some start of it has no flat triangle, else convex
## pieces of it that have: it is cut along a chord, each side again if need be. (A seam edge split
## at many vertices makes a long ring, and a rectangle with straight runs of vertices on two of its
## sides has no start at all: the server loses such a polygon, a point inside it answers with one on
## the seam.)
static func _pieces(
	vertices: PackedVector2Array, ring: PackedInt32Array,
) -> Array[PackedInt32Array]:
	var pieces: Array[PackedInt32Array] = []
	var chord := Vector2i(-1, -1)
	if ring.size() > 3 and (
		ring.size() > NavMerge.MAX_CORNERS or NavMerge.fan_start(vertices, ring) < 0
	):
		chord = _chord(vertices, ring)
	if chord.x < 0:
		pieces.append(NavMerge.fan_first(vertices, ring))
		return pieces
	pieces.append_array(_pieces(vertices, ring.slice(chord.x, chord.y + 1)))
	pieces.append_array(_pieces(vertices, ring.slice(chord.y) + ring.slice(0, chord.x + 1)))
	return pieces


## The positions `(i, j)` in `ring` of the ends of the chord that cuts it most evenly in two,
## leaving out a chord that runs along a straight side; (-1, -1) for none.
static func _chord(vertices: PackedVector2Array, ring: PackedInt32Array) -> Vector2i:
	var best := Vector2i(-1, -1)
	var widest := ring.size()
	var n := ring.size()
	for i in n:
		for j in range(i + 2, n):
			if j - i > n - 2:
				continue
			var larger := maxi(j - i + 1, n - (j - i) + 1)
			if larger < widest and not _straight(vertices, ring, i, j):
				widest = larger
				best = Vector2i(i, j)
	return best


## Whether the vertices of `ring` from position `i` to `j`, or from `j` round to `i`, lie on one
## straight line (the chord `i`-`j` is a side of the polygon, not a cut across it).
static func _straight(
	vertices: PackedVector2Array, ring: PackedInt32Array, i: int, j: int,
) -> bool:
	var a := vertices[ring[i]]
	var b := vertices[ring[j]]
	var inside := true
	var outside := true
	for k in ring.size():
		var off := absf((b - a).cross(vertices[ring[k]] - a))
		if off > NavMerge.STRAIGHT:
			if k > i and k < j:
				inside = false
			else:
				outside = false
	return inside or outside


## `ring` with the seam vertices in `cuts` inserted into each of its edges that lies on a seam
## (`ring` itself, as a copy, when none is). `seen` holds the seam vertices' indexes (by position).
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
	return out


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
