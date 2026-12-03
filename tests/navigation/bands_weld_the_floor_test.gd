extends GameTest
## A floor of a district's size is baked in bands side by side on threads (`NavBands`), and the
## bands make one floor: the same area as a bake in one piece (to a few millionths: a contour's
## corner moves by up to 0.8 cells), a seam is welded (two polygon edges that overlap along it
## are one edge to the server, the same two ends, so a walker crosses it where both bands' floors
## are walkable, with no pass joining free edges: `NavSource.tune_map`), every point of the floor
## answers a closest-point query with itself (a polygon the weld re-fanned still holds its inside:
## `NavMerge.fan_first`), and no route one map walks is lost on the other.
## The server's A* picks a corridor of polygons by their edges' middles, so two meshes of one floor
## (the baker cuts it into regions another way near a seam) answer the same question with routes
## about 10 to 30% apart, either way, where the corridors differ: a route that crosses a seam
## crosses it at one of the pieces its edge was split into, which is not always where the straight
## line does (a 500 to 850 px walk across a seam came out 5 to 27% longer in one of the seeds; the
## 12 px crossings every 48 px along the seams are the same walk, `_check_crossings`). So the
## length of a route between two rooms has only a loose bound, a sanity check on the weld, and the
## strict checks are the ones a corridor cannot move.

const Seams := preload("res://tests/_navigation/seam_probe.gd")
## A seed with angled parking lots and curbside parking that the bands weld to one floor. On some
## seeds they do not yet: the seam crossings' detour passes `ROUTE_SLACK` (2.90 to 9.94 px against
## 2.0: seeds 5, 12 and 424242), or a seam edge is off the bands' map (seed 2). That is a bake
## problem apart from the parking (seed 5 has no angled lot); #323 tracks the weld.
const SEED := 10
## What a straight walk across a seam may differ by (px) between the two bakes: half a cell of the
## bake's grid (measured: 1.3 at most over seven seeds).
const ROUTE_SLACK := 2.0
## What a route between two rooms may differ by between the two bakes, as a part of its length: a
## sanity bound on the corridor's spread (measured: 0.86 to 1.32), not a check of the weld.
const ROUTE_RATIO := 1.4
## How many room middles routes are asked between (every ordered pair is a route).
const SPOTS := 24
## How far apart (px) along a seam the probes crossing it are, and how far each stands from it.
const PROBE_STEP := 48.0
const PROBE_OUT := 12.0
## The most the two bakes' areas may differ by, as a part of the one-piece bake's (measured: 7e-5
## at most over seven seeds).
const AREA_SLACK := 0.0002
## How near (px) a point is to be to its own closest point on the map, to be on it, and how far
## (px) into a polygon from its seam edge a point is put.
const ON_MAP := 0.5
const INSET := 1.0

## The maps of the one-piece bake and of the bands' (`_map_of`), and where the plan's origin is
## in the world.
var _one: RID
var _many: RID
var _origin: Vector2


func describe() -> Dictionary:
	return {
		"name": "A district's floor baked in bands is one welded floor",
		"description": "The planning bake of a district in bands has the area and the routes of "
			+ "the bake in one piece, and every seam is welded.",
		"tags": ["navigation", "bake", "district"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(_seed())
	s.switch(&"nav.rebake", false)
	if _without_curbs():
		s.switch(&"worldgen.curbs", false)


## Whether a road of the district has curbside parking.
func _parked() -> bool:
	var picks := DistrictCurbs.choose_all(_seed())
	return (picks["across"] + picks["down"]).any(
		func(pick: Dictionary) -> bool: return pick["option"] != DistrictCurbs.NONE,
	)


## The district's seed.
func _seed() -> int:
	return SEED


## Whether the district is built without curbside parking. Only for a seed whose measured
## crossing detour is over `ROUTE_SLACK` with it (its test says by how much): the baker's corridors
## across a seam differ there on open floor, and no floor of ours is in its way (the nav bake reads
## no street floor, only walls and holes).
func _without_curbs() -> bool:
	return false


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var district: Node2D = t.world.district
	var planning := t.world.find_children(
		"NavRegion", "NavigationRegion3D", true, false,
	)[0] as NavigationRegion3D
	if not t.require(_parked() or _without_curbs(), "premise: a road has curbside parking"):
		return
	var site := NavWorld.site_holding(planning)
	var furniture := NavBuilder.furniture_holes(district)
	var box := _floor_box(site)
	var count := NavBands.count_for(box)
	if not t.require(count >= 2, "premise: the district's floor is baked in bands (%d)" % count):
		return
	var whole := _baked(site, furniture, 1)
	var banded := _baked(site, furniture, 0)
	var lines := NavBands.lines_of(box, count)
	_check_area(t, whole, banded)
	_check_welded(t, banded, lines)
	_one = _map_of(planning, whole)
	_many = _map_of(planning, banded)
	await t.frames(3)
	_origin = NavPlan.global_of(planning, Vector2.ZERO)
	_check_on_the_map(t, banded, lines)
	_check_routes(t, WorldGen.district_rooms(district))
	_check_crossings(t, planning, lines)


## A bake of the district's planning job in `bands` bands (0: as many as it wants).
func _baked(site: NavSite, furniture: Array, bands: int) -> NavigationPolygon:
	var job := NavSource.job(site, furniture)
	NavSource.bake_polygon(job["poly"], job["source"], site.house.position, [], bands)
	return job["poly"]


## The box the floor of a bake of `site` is made in, in the house's frame: its bounds on whole
## cells of the world's grid.
func _floor_box(site: NavSite) -> AABB:
	var grid := NavSource.CELL_SIZE
	var origin := site.house.position
	var low := (site.bounds.position / grid).floor() * grid - origin
	var high := (site.bounds.end / grid).ceil() * grid - origin
	return AABB(Vector3(low.x, 0.0, low.y), Vector3(high.x - low.x, 0.0, high.y - low.y))


## The walkable area of the two bakes is the same floor.
func _check_area(t: TestContext, whole: NavigationPolygon, banded: NavigationPolygon) -> void:
	var one := _area(whole)
	var many := _area(banded)
	t.check(
		absf(many - one) <= one * AREA_SLACK,
		"the bands' mesh covers the floor of the one-piece bake (%.0f against %.0f px squared)"
			% [many, one],
	)


func _area(poly: NavigationPolygon) -> float:
	var total := 0.0
	var vertices := poly.vertices
	for i in poly.get_polygon_count():
		var ring := poly.get_polygon(i)
		var twice := 0.0
		for k in ring.size():
			twice += vertices[ring[k]].cross(vertices[ring[(k + 1) % ring.size()]])
		total += absf(twice) * 0.5
	return total


## Along each seam, two polygon edges that overlap are the same edge, and every polygon has at
## most the corners a merged one may.
func _check_welded(t: TestContext, banded: NavigationPolygon, lines: PackedFloat64Array) -> void:
	var faults := 0
	var seen := 0
	for i in range(1, lines.size() - 1):
		var above: Array[Vector2] = []
		var below: Array[Vector2] = []
		_edges_on(banded, lines[i], above, below)
		seen += above.size() + below.size()
		for e in above:
			for f in below:
				if minf(e.y, f.y) - maxf(e.x, f.x) > 0.01 and e != f:
					faults += 1
	t.check(seen > 0, "premise: polygon edges lie on the seams (%d)" % seen)
	t.expect_eq(faults, 0, "no two edges overlap along a seam without being the same edge")
	var widest := 0
	for i in banded.get_polygon_count():
		widest = maxi(widest, banded.get_polygon(i).size())
	t.check(
		widest <= NavMerge.MAX_CORNERS,
		"no polygon has more than %d corners (%d)" % [NavMerge.MAX_CORNERS, widest],
	)


## The edges of `poly` lying on the line y = `line`, as `(from x, to x)`, those of polygons on its
## upper side in `above` and the lower side's in `below`.
func _edges_on(
	poly: NavigationPolygon, line: float, above: Array[Vector2], below: Array[Vector2],
) -> void:
	var vertices := poly.vertices
	for i in poly.get_polygon_count():
		var ring := poly.get_polygon(i)
		var side := 0.0
		for index in ring:
			side += vertices[index].y - line
		for k in ring.size():
			var p := vertices[ring[k]]
			var q := vertices[ring[(k + 1) % ring.size()]]
			if absf(p.y - line) > 0.01 or absf(q.y - line) > 0.01:
				continue
			var edge := Vector2(minf(p.x, q.x), maxf(p.x, q.x))
			if side < 0.0:
				above.append(edge)
			else:
				below.append(edge)


## Every polygon's middle, and a point just inside each seam edge, is on the bands' map: a query
## there answers with the point itself. (A polygon the weld re-fanned that the server's fan from its
## first vertex loses part of would answer with a point on the map's edge.)
func _check_on_the_map(
	t: TestContext, banded: NavigationPolygon, lines: PackedFloat64Array,
) -> void:
	var middles := 0
	var inset := 0
	var off: Array[Vector2] = []
	var vertices := banded.vertices
	for i in banded.get_polygon_count():
		var ring := banded.get_polygon(i)
		var middle := Vector2.ZERO
		for index in ring:
			middle += vertices[index] / ring.size()
		middles += 1
		if not _on_map(middle):
			off.append(middle)
		for k in ring.size():
			var p := vertices[ring[k]]
			var q := vertices[ring[(k + 1) % ring.size()]]
			if _seam_of(lines, p, q) < 0:
				continue
			inset += 1
			var near := (p + q) * 0.5 + (middle - (p + q) * 0.5).normalized() * INSET
			if not _on_map(near):
				off.append(near)
	t.check(
		middles > 100 and inset > 10,
		"premise: points to ask about (%d, %d)" % [middles, inset],
	)
	t.check(
		off.is_empty(),
		"every polygon's middle and a point inside each seam edge is on the bands' map; not: %s"
			% [off.slice(0, 4)],
	)


## The inner line of `lines` that the edge `p` to `q` lies on, -1 for none.
func _seam_of(lines: PackedFloat64Array, p: Vector2, q: Vector2) -> int:
	for i in range(1, lines.size() - 1):
		if absf(p.y - lines[i]) < 0.01 and absf(q.y - lines[i]) < 0.01:
			return i
	return -1


## Whether the bands' map has `point` (a plan point of the region) on it.
func _on_map(point: Vector2) -> bool:
	var world := _origin + point
	return NavPlan.closest(_many, world).distance_to(world) < ON_MAP


## The same routes on the two bakes, between room middles: none is lost, and the lengths are the
## same within the corridor's spread (`ROUTE_RATIO`).
func _check_routes(t: TestContext, rooms: Array) -> void:
	var spots: Array[Vector2] = []
	for i in range(0, rooms.size(), maxi(1, int(rooms.size() / float(SPOTS)))):
		spots.append(NavPlan.closest(_one, (rooms[i]["rect"] as Rect2).get_center()))
	var asked := _ratios(Seams.all_pairs(_one, spots), Seams.all_pairs(_many, spots))
	t.check(
		asked["reach"] == 0
		and asked["worst"] <= ROUTE_RATIO
		and asked["best"] >= 1.0 / ROUTE_RATIO,
		"%d routes between room middles: %d reached by one bake only, the bands' routes from "
			% [spots.size() * spots.size(), asked["reach"]]
		+ "%.3f to %.3f of the one-piece bake's length" % [asked["best"], asked["worst"]],
	)


## Straight crossings of each seam are walked alike by the two maps.
func _check_crossings(
	t: TestContext, planning: NavigationRegion3D, lines: PackedFloat64Array,
) -> void:
	var crossings := _crossings(_one, planning, lines)
	if not t.require(
		crossings.size() > 10,
		"premise: probes cross the seams (%d)" % crossings.size(),
	):
		return
	var walked := Seams.compare(Seams.both_ways(_one, crossings), Seams.both_ways(_many, crossings))
	t.check(
		walked["reach"] == 0 and walked["detour"] <= ROUTE_SLACK,
		"%d crossings of a seam: %d reached by one bake only, the longest detour %.2f px"
			% [crossings.size() * 2, walked["reach"], walked["detour"]],
	)


## How the answers `many` compare with `one`: `{ reach, best, worst }`, how many one finds a path
## to the end for and the other does not, and the least and the greatest length of a route in
## `many` as a part of the same route's in `one`.
func _ratios(one: Array[PackedVector2Array], many: Array[PackedVector2Array]) -> Dictionary:
	var out := { "reach": 0, "best": 1.0, "worst": 1.0 }
	for i in one.size():
		var a := NavBuilder.path_length(one[i])
		var b := NavBuilder.path_length(many[i])
		if one[i].is_empty() != many[i].is_empty():
			out["reach"] += 1
		elif a > 0.0:
			out["best"] = minf(out["best"], b / a)
			out["worst"] = maxf(out["worst"], b / a)
	return out


## A map of its own holding a region of `poly`, laid where `planning` is.
func _map_of(planning: NavigationRegion3D, poly: NavigationPolygon) -> RID:
	var map := NavMaps.make()
	var region := NavigationRegion3D.new()
	NavPlan.assign(region, poly)
	region.set_navigation_map(map)
	planning.add_child(region)
	region.tree_exited.connect(func() -> void: NavMaps.release(map), CONNECT_ONE_SHOT)
	return map


## Pairs of points `PROBE_OUT` px either side of each seam, `PROBE_STEP` px apart along it, where
## the one-piece map has floor at both and walks it in a straight line (the floor is open there).
func _crossings(
	one: RID, planning: NavigationRegion3D, lines: PackedFloat64Array,
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var origin := NavPlan.global_of(planning, Vector2.ZERO)
	var span := NavPlan.polygon_of(planning).vertices
	var low := span[0].x
	var high := span[0].x
	for v in span:
		low = minf(low, v.x)
		high = maxf(high, v.x)
	for i in range(1, lines.size() - 1):
		var x := low
		while x < high:
			var above := origin + Vector2(x, lines[i] - PROBE_OUT)
			var below := origin + Vector2(x, lines[i] + PROBE_OUT)
			var path := NavPlan.path(one, above, below)
			var straight := above.distance_to(below)
			if (
				not path.is_empty() and NavBuilder.path_length(path) <= straight + 0.5
				and NavPlan.closest(one, above).distance_to(above) < 0.5
				and NavPlan.closest(one, below).distance_to(below) < 0.5
			):
				out.append(PackedVector2Array([above, below]))
			x += PROBE_STEP
	return out
