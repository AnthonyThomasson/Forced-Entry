extends GameTest
## A floor of a district's size is baked in bands side by side on threads (`NavBands`), and the
## bands make one floor: the same area as a bake in one piece, the same routes (a route may differ
## by a cell: the baker cuts the floor into regions a different way near a seam, and a contour's
## corner moves by up to 0.8 cells), and a seam is welded: two polygon edges that overlap along it
## are one edge to the server (the same two ends), so a walker crosses it where both bands'
## floors are walkable, with no pass joining free edges (`NavSource.tune_map`).

const Seams := preload("res://tests/_navigation/seam_probe.gd")
const SEED := 424_242
## What a straight walk across a seam may differ by (px) between the two bakes: a cell of the
## bake's grid.
const ROUTE_SLACK := 4.0
## The most a route between rooms may differ by between the two bakes, as a part of its length.
const ROUTE_RATIO := 1.1
## How many room middles routes are asked between (every ordered pair is a route).
const SPOTS := 24
## How far apart (px) along a seam the probes crossing it are, and how far each stands from it.
const PROBE_STEP := 48.0
const PROBE_OUT := 12.0
## The most the two bakes' areas may differ by, as a part of the one-piece bake's.
const AREA_SLACK := 0.002


func describe() -> Dictionary:
	return {
		"name": "A district's floor baked in bands is one welded floor",
		"description": "The planning bake of a district in bands has the area and the routes of "
			+ "the bake in one piece, and every seam is welded.",
		"tags": ["navigation", "bake", "district"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var district: Node2D = t.world.district
	var planning := t.world.find_children(
		"NavRegion", "NavigationRegion3D", true, false,
	)[0] as NavigationRegion3D
	var site := NavBuilder.site_of(planning, district, WorldGen.district_rooms(district))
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
	await _check_routes(t, planning, whole, banded, lines)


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


## The same routes on the two bakes: between room middles, and across each seam.
func _check_routes(
	t: TestContext,
	planning: NavigationRegion3D,
	whole: NavigationPolygon,
	banded: NavigationPolygon,
	lines: PackedFloat64Array,
) -> void:
	var rooms := WorldGen.district_rooms(t.world.district)
	var one := _map_of(planning, whole)
	var many := _map_of(planning, banded)
	await t.frames(3)
	var spots: Array[Vector2] = []
	for i in range(0, rooms.size(), maxi(1, int(rooms.size() / float(SPOTS)))):
		spots.append(NavPlan.closest(one, (rooms[i]["rect"] as Rect2).get_center()))
	var asked := _ratios(Seams.all_pairs(one, spots), Seams.all_pairs(many, spots))
	t.check(
		asked["reach"] == 0
		and asked["worst"] <= ROUTE_RATIO
		and asked["best"] >= 1.0 / ROUTE_RATIO,
		"%d routes between room middles: %d reached by one bake only, the bands' routes from "
			% [spots.size() * spots.size(), asked["reach"]]
		+ "%.3f to %.3f of the one-piece bake's length" % [asked["best"], asked["worst"]],
	)
	var crossings := _crossings(one, planning, lines)
	if not t.require(
		crossings.size() > 10,
		"premise: probes cross the seams (%d)" % crossings.size(),
	):
		return
	var walked := Seams.compare(Seams.both_ways(one, crossings), Seams.both_ways(many, crossings))
	t.check(
		walked["reach"] == 0 and walked["detour"] <= ROUTE_SLACK,
		"%d crossings of a seam: %d reached by one bake only, the longest detour %.2f px"
			% [crossings.size() * 2, walked["reach"], walked["detour"]],
	)


## How the answers `many` compare with `one`: `{ reach, best, worst }`, how many one finds a path
## to the end for and the other does not, and the least and the greatest length of a route in
## `many` as a part of the same route's in `one`. Which polygons a route goes through is the
## server's search over the mesh, so it differs from a mesh to the other by a few percent either
## way, though both are the floor's shortest path to within that.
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
	var map := NavSource.new_map()
	var region := NavigationRegion3D.new()
	NavPlan.assign(region, poly)
	region.set_navigation_map(map)
	planning.add_child(region)
	region.tree_exited.connect(func() -> void: NavigationServer3D.free_rid(map), CONNECT_ONE_SHOT)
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
