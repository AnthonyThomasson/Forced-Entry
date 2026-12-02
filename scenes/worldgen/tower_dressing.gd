class_name TowerDressing
## World Generation domain: what makes a district's tower read as TALL from above. The podium band
## of concrete segments with pillars along the outside of its exterior walls, broken at every front
## and exit doorway (a catalogue row through `ObjectFactory`), and an awning and a glyph sign over
## its front door that fade (in 3D) while a character stands under them. (Its long hard street
## shadow is the sun's, cast by the 3D walls.) Each tower is dressed from what it published
## (`WorldGen.get_rooms` and `get_openings`), so a tower turned or mirrored is dressed the way it
## stands.

## A run of exterior wall abuts another room when their faces are this close (px).
const ABUT := 1.0
## The sign hangs this far past the door's edge along the wall.
const SIGN_GAP := 24.0
## Lengths of wall are told apart to this many px (a power of two: a sixteenth).
const LENGTH_GRID := 0.0625


## Dress `tower` (a `DistrictReads.get_towers` entry): returns `{ podium, awning, sign }`, `podium`
## the segment pieces and `awning` / `sign` the pieces over the front door (null when no wall run
## holds the sign), all children of the tower's node.
static func dress(tower: Dictionary) -> Dictionary:
	var node: Node2D = tower["node"]
	var rooms: Array = WorldGen.get_rooms(node)
	var openings: Array = WorldGen.get_openings(node)
	var half := float(HouseSpawner.plan_of(tower["plan"])["wall_thickness"]) * 0.5
	var runs := exterior_runs(rooms)
	var hangings := _hangings(node, tower["front"], runs)
	return {
		"podium": _podium(node, runs, openings, rooms, half),
		"awning": hangings["awning"],
		"sign": hangings["sign"],
	}


## The stretches of exterior wall of `rooms` (`{ key, type, rect }`): `[{ out, line, from, to }]`,
## `out` the unit normal pointing away from the tower, `line` the wall's centreline along `out`
## (`point.dot(out)`) and `from`..`to` its stretch along the wall's axis (`point.dot(axis)`, the
## axis `Vector2(|out.y|, |out.x|)`). Each side of each room, less what another room's wall abuts.
static func exterior_runs(rooms: Array) -> Array:
	var runs: Array = []
	for room: Dictionary in rooms:
		var rect: Rect2 = room["rect"]
		for out: Vector2 in DistrictLayout.SIDES:
			var axis := _axis(out)
			var line := _face(rect, out, true)
			var abutted: Array[Vector2] = []
			for other: Dictionary in rooms:
				if other != room and absf(_face(other["rect"], out, false) - line) <= ABUT:
					abutted.append(_span(other["rect"], axis))
			for free in _free(_span(rect, axis), abutted):
				runs.append({ "out": out, "line": line, "from": free.x, "to": free.y })
	return runs


## The lengths (px) of the podium segments a tower of `rooms` stands with, each once: with no
## `openings` as if no doorway cut its walls (the part of a district's podium art that is the same
## from tower to tower), with a plan's `openings` the doorway cuts too (a plan's doorways are the
## same wherever the tower stands).
static func plan_segment_lengths(rooms: Array, openings: Array = []) -> Array[float]:
	var lengths: Array[float] = []
	for run: Dictionary in exterior_runs(rooms):
		for span in _free(Vector2(run["from"], run["to"]), _door_cuts(run, openings)):
			var length := _step(span)
			if not lengths.has(length):
				lengths.append(length)
	return lengths


## The unit axis along the wall a normal `out` stands on.
static func _axis(out: Vector2) -> Vector2:
	return Vector2(absf(out.y), absf(out.x))


## `rect`'s extent along `axis`, as (low, high).
static func _span(rect: Rect2, axis: Vector2) -> Vector2:
	return Vector2(rect.position.dot(axis), rect.end.dot(axis))


## The coordinate along `out` of the face of `rect` on the `out` side (`far` true) or the opposite
## side (false).
static func _face(rect: Rect2, out: Vector2, far: bool) -> float:
	var positive := out.x + out.y > 0.0
	return (rect.end if positive == far else rect.position).dot(out)


## The parts of `span` (low, high) left once the spans of `cuts` are removed, as (low, high)
## pairs at least `podium_min` long.
static func _free(span: Vector2, cuts: Array[Vector2]) -> Array[Vector2]:
	var sorted := cuts.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var pieces: Array[Vector2] = []
	var at := span.x
	for cut: Vector2 in sorted:
		pieces.append(Vector2(at, minf(cut.x, span.y)))
		at = maxf(at, cut.y)
	pieces.append(Vector2(at, span.y))
	var out: Array[Vector2] = []
	for piece in pieces:
		if _length_of(piece) >= WorldGenTowerConfig.podium_min:
			out.append(piece)
	return out


## The podium segments round the tower's exterior walls, under a `Podium` node of `node`.
static func _podium(
	node: Node2D,
	runs: Array,
	openings: Array,
	rooms: Array,
	half: float,
) -> Array:
	var holder := Node2D.new()
	holder.name = "Podium"
	node.add_child(holder)
	var pieces: Array = []
	for run: Dictionary in runs:
		for span in _free(Vector2(run["from"], run["to"]), _door_cuts(run, openings)):
			for part in _parts(span):
				var piece := _segment(holder, run, part, rooms, half)
				if piece != null:
					pieces.append(piece)
	return pieces


## The spans of `run`'s wall a front or exit doorway on it takes: its width and the door gap each
## side.
static func _door_cuts(run: Dictionary, openings: Array) -> Array[Vector2]:
	var cuts: Array[Vector2] = []
	var out: Vector2 = run["out"]
	var axis := _axis(out)
	for door: Dictionary in openings:
		var pos: Vector2 = door["pos"]
		if (not (door.get("front", false) or door.get("exit", false))
				or absf(pos.dot(out) - float(run["line"])) > ABUT):
			continue
		var reach: float = float(door["width"]) * 0.5 + WorldGenTowerConfig.podium_door_gap
		cuts.append(Vector2(pos.dot(axis) - reach, pos.dot(axis) + reach))
	return cuts


## The length of a stretch `span` (low, high) of wall, to `LENGTH_GRID`: the stretch is a whole
## number of grid steps wherever the tower stands in the plan (walls on the half px, doors cut at
## the quarter), but its two ends are floats far from the origin and their difference carries the
## rounding of where the tower stands, down to a fraction of a step. Snapped, it is the plan's own
## length again, so the art of a segment (cached by its size, which the pre-warm asks for from the
## plan, `plan_segment_lengths`) is the same wherever the tower stands.
static func _length_of(span: Vector2) -> float:
	return snappedf(span.y - span.x, LENGTH_GRID)


## The length of each of the equal parts `span` is cut into (`_parts`): at most `podium_segment`.
static func _step(span: Vector2) -> float:
	var length := _length_of(span)
	return length / float(ceili(length / WorldGenTowerConfig.podium_segment))


## `span` cut into equal parts, each `(from, to, length)`, the length `_step`.
static func _parts(span: Vector2) -> Array[Vector3]:
	var step := _step(span)
	var count := roundi(_length_of(span) / step)
	var parts: Array[Vector3] = []
	for i in count:
		parts.append(Vector3(span.x + step * i, span.x + step * (i + 1), step))
	return parts


## One podium segment over `part` (`_parts`) of `run`, outside the wall; null where it would stand
## in another room's wall (a narrow notch).
static func _segment(
	holder: Node2D,
	run: Dictionary,
	part: Vector3,
	rooms: Array,
	half: float,
) -> Node:
	var definition := ObjectDefinitions.get_definition("podium").duplicate(true)
	var depth: float = WorldGenTowerConfig.podium_depth
	var out: Vector2 = run["out"]
	var axis := _axis(out)
	var size := axis * part.z + out.abs() * depth
	var along := part.x + (part.y - part.x) * 0.5
	var centre := axis * along + out * (float(run["line"]) + half + depth * 0.5)
	var area := Rect2(centre - size * 0.5, size)
	for room: Dictionary in rooms:
		if area.intersects((room["rect"] as Rect2).grow(half)):
			return null
	definition["size"] = size
	return ObjectFactory.spawn(definition, holder.to_local(centre), holder, { "facing": out })


## The awning over `front` (an opening) and the glyph sign beside it, under a `Door Dressing` node
## of `node`: `{ awning, sign }`. The sign hangs on the wall at the side of the door whose stretch
## of exterior wall (`runs`) holds it; null when neither does.
static func _hangings(node: Node2D, front: Dictionary, runs: Array) -> Dictionary:
	var holder := Node2D.new()
	holder.name = "Door Dressing"
	node.add_child(holder)
	var pos: Vector2 = front["pos"]
	var out: Vector2 = (front["outward"] as Array)[0]
	var facing := { "facing": out }
	var awning := ObjectFactory.spawn(
		ObjectDefinitions.get_definition("awning"),
		holder.to_local(pos),
		holder,
		facing,
	)
	var along := _axis(out)
	var reach := float(front["width"]) * 0.5 + SIGN_GAP
	for side: float in [reach, -reach]:
		var at: Vector2 = pos + along * side
		if _on_wall(runs, out, at):
			var sign_piece := ObjectFactory.spawn(
				ObjectDefinitions.get_definition("glyph_sign"),
				holder.to_local(at),
				holder,
				facing,
			)
			return { "awning": awning, "sign": sign_piece }
	return { "awning": awning, "sign": null }


## Whether the point `at` lies on a stretch of exterior wall facing `out`.
static func _on_wall(runs: Array, out: Vector2, at: Vector2) -> bool:
	var axis := _axis(out)
	return runs.any(
		func(r: Dictionary) -> bool:
			return (
				r["out"] == out
				and absf(at.dot(out) - float(r["line"])) <= ABUT
				and at.dot(axis) >= float(r["from"])
				and at.dot(axis) <= float(r["to"])
			),
	)
