extends RefCounted
## A district's junctions for the turn tests (not a test): every turn of the sixteen junctions and
## its shape, the line a driver takes through one, and what the body came near while it drove it.
## Read from the built district (`DistrictReads`) and the layout it was built from
## (`DistrictLayout.compute`: the roads' widths and parked sides). Distances are px.

## The bodies the spec gives (docs/vehicles.md), long x wide, measured as full rectangles (a
## chamfered corner only clears by more).
const BODIES := { &"car": Vector2(220.0, 110.0), &"van": Vector2(260.0, 125.0) }
## The spec's number: what a parked side adds to its road.
const PARKED := 145.0
## What lies past a clearance this small (px) is not looked at.
const NEAR := 150.0


## The district `root` built from `seed_` as the turns read it, at the config in force now.
static func read(root: Node2D, seed_: int) -> Town:
	var layout := DistrictLayout.compute(seed_, "")
	var floors := DistrictReads.get_district_street(root)
	var delta: Vector2 = (
		(floors[0]["rect"] as Rect2).position - (layout["streets"][0]["rect"] as Rect2).position
	)
	var town := Town.new()
	town.extent = DistrictLayout.shifted(layout["extent"], delta)
	for floor_: Dictionary in floors:
		if floor_["kind"] == "sidewalk":
			town.walks.append(floor_["rect"])
	for piece: Dictionary in layout["streets"]:
		if piece["role"] != "junction":
			continue
		var rect := DistrictLayout.shifted(piece["rect"], delta)
		for axis in 2:
			if not town.lines[axis].has(rect.position[axis]):
				town.lines[axis].append(rect.position[axis])
	town.lines[0].sort()
	town.lines[1].sort()
	town.widths = [layout["roads"]["across"], layout["roads"]["down"]]
	town.picks = [layout["curbs"]["across"], layout["curbs"]["down"]]
	return town


## Every turn of the district's sixteen junctions.
static func turns(town: Town) -> Array[Turn]:
	var out: Array[Turn] = []
	for i in 4:
		for j in 4:
			out.append_array(_turns_at(town, i, j))
	return out


## The turns of junction `(i, j)`: from each of its roads into each road across it.
static func _turns_at(town: Town, i: int, j: int) -> Array[Turn]:
	var out: Array[Turn] = []
	var there := _arms(i, j)
	for from: Vector2 in there:
		for to: Vector2 in there:
			if absf(from.dot(to)) < 0.5:
				out.append(_turn(town, i, j, from, to))
	return out


## The ways a road leads out of junction `(i, j)`.
static func _arms(i: int, j: int) -> Array:
	return [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT].filter(
		func(arm: Vector2) -> bool:
			var at := Vector2(i, j) + arm
			return at.x >= 0 and at.x <= 3 and at.y >= 0 and at.y <= 3,
	)


## The turn at junction `(i, j)`: in by its arm `from`, out by its arm `to`.
static func _turn(town: Town, i: int, j: int, from: Vector2, to: Vector2) -> Turn:
	var turn := Turn.new()
	turn.junction = Vector2i(i, j)
	turn.h_in = -from
	turn.h_out = to
	turn.right = turn.h_in.cross(turn.h_out) > 0.0
	# A road along y is one of `across` (axis 0), its index the junction's column.
	var a := _road(town, turn.h_in, i, j)
	var b := _road(town, turn.h_out, i, j)
	turn.a_centre = a.centre
	turn.b_centre = b.centre
	turn.a_sides = a.sides
	turn.b_sides = b.sides
	turn.area = Rect2(
		town.lines[0][i],
		town.lines[1][j],
		town.widths[0][i],
		town.widths[1][j],
	)
	turn.b_edges = b.edges
	return turn


## The road of junction `(i, j)` that a vehicle heading `heading` drives along.
static func _road(town: Town, heading: Vector2, i: int, j: int) -> Road:
	var axis := 0 if heading.x == 0.0 else 1
	var k := i if axis == 0 else j
	var pick: Dictionary = town.picks[axis][k]
	var drive: float = town.widths[axis][k] - PARKED * (pick["sides"] as Array).size()
	var across := Vector2.RIGHT if axis == 0 else Vector2.DOWN
	var from: float = town.lines[axis][k] + float(pick["lead"])
	var road := Road.new()
	road.centre = across * (from + drive * 0.5)
	var right := heading.rotated(PI * 0.5).round()
	for toward: Vector2 in [right, -right]:
		road.sides.append(_side(pick, toward, across, k))
	road.edges = _edges(pick, across, Vector2(from, from + drive))
	return road


## What lies on the `toward` side of road `k` of choice `pick`: past an outer road, the shells.
static func _side(pick: Dictionary, toward: Vector2, across: Vector2, k: int) -> String:
	if (k == 0 and toward == -across) or (k == 3 and toward == across):
		return "shell"
	if not (pick["sides"] as Array).has(toward):
		return "walk"
	return "kerb" if DistrictCurbs.is_cut(pick, toward) else "lane"


## The asphalt's edges across a road whose driving lanes lie between `lanes` (low, high): a
## parking lane widens them.
static func _edges(pick: Dictionary, across: Vector2, lanes: Vector2) -> Vector2:
	for toward: Vector2 in pick["sides"]:
		if not DistrictCurbs.is_cut(pick, toward):
			if toward == across:
				lanes.y += PARKED
			else:
				lanes.x -= PARKED
	return lanes


## The shape of a turn: which way, and what lies on the right and left of both arms.
static func shape_of(turn: Turn) -> String:
	return "%s %s>%s" % [
		"right" if turn.right else "left",
		"/".join(turn.a_sides),
		"/".join(turn.b_sides),
	]


## How near (px) the body `corners` come to the sidewalks of `town` or past its streets' edge
## (negative: that deep over).
static func clearance(town: Town, walks: Array, corners: PackedVector2Array) -> float:
	var best := NEAR
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for c in corners:
		bounds = bounds.expand(c)
		best = minf(best, minf(c.x - town.extent.position.x, town.extent.end.x - c.x))
		best = minf(best, minf(c.y - town.extent.position.y, town.extent.end.y - c.y))
	for walk: Rect2 in walks:
		if bounds.grow(maxf(best, 0.0)).intersects(walk, true):
			best = minf(best, _gap(corners, walk))
	return best


## The distance between the rectangle `corners` and `walk`; negative, the least depth to part them.
static func _gap(corners: PackedVector2Array, walk: Rect2) -> float:
	var rect := PackedVector2Array([
		walk.position,
		Vector2(walk.end.x, walk.position.y),
		walk.end,
		Vector2(walk.position.x, walk.end.y),
	])
	var depth := INF
	var along := (corners[1] - corners[0]).normalized()
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN, along, along.orthogonal()]:
		var a := _span(corners, axis)
		var b := _span(rect, axis)
		depth = minf(depth, minf(a.y - b.x, b.y - a.x))
		if depth <= 0.0:
			break
	if depth > 0.0:
		return -depth
	var best := INF
	for c in corners:
		best = minf(best, c.distance_to(c.clamp(walk.position, walk.end)))
	for p in rect:
		for i in 4:
			var near := Geometry2D.get_closest_point_to_segment(p, corners[i], corners[(i + 1) % 4])
			best = minf(best, p.distance_to(near))
	return best


## Where `points` lie along `axis`: (lowest, highest).
static func _span(points: PackedVector2Array, axis: Vector2) -> Vector2:
	var out := Vector2(INF, -INF)
	for p in points:
		var at := p.dot(axis)
		out = Vector2(minf(out.x, at), maxf(out.y, at))
	return out


## The corners of a `kind`'s body with its centre at `centre` and its nose toward `forward`.
static func body(kind: StringName, centre: Vector2, forward: Vector2) -> PackedVector2Array:
	var half: Vector2 = BODIES[kind] * 0.5
	var f := forward * half.x
	var r := forward.orthogonal() * half.y
	return PackedVector2Array([
		centre + f + r, centre + f - r, centre - f - r, centre - f + r,
	])


## A district's streets as the turns read them.
class Town:
	## The rects of its sidewalk and kerb extension floors.
	var walks: Array = []
	## The rect of its streets.
	var extent: Rect2
	## Where each road starts across itself: x of the four along y, y of the four along x.
	var lines: Array = [[], []]
	## Their built widths, and their curbside parking.
	var widths: Array
	var picks: Array

	## The sidewalks near the turn at `area`.
	func walks_by(area: Rect2) -> Array:
		var near := area.grow(900.0)
		return walks.filter(func(w: Rect2) -> bool: return near.intersects(w))


class Road:
	## A point on the middle line of its driving lanes (its other coordinate 0).
	var centre: Vector2
	## What lies on the driver's right and left: `walk`, `lane`, `kerb` or `shell`.
	var sides: PackedStringArray = []
	## Its asphalt's edges across it.
	var edges: Vector2


## One turn at one junction.
class Turn:
	var junction: Vector2i
	var h_in: Vector2
	var h_out: Vector2
	var right: bool
	var a_centre: Vector2
	var b_centre: Vector2
	var a_sides: PackedStringArray
	var b_sides: PackedStringArray
	## The asphalt's edges across the exit road.
	var b_edges: Vector2
	## The junction's rect.
	var area: Rect2

	func label() -> String:
		return "junction %s heading %s turning %s to %s" % [
			junction, h_in, "right" if right else "left", h_out,
		]
