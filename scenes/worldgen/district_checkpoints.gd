class_name DistrictCheckpoints
## World Generation domain: the security checkpoints of a district, as pure data before any node.
## The seed opens the ring of shells at `WorldGenCheckpointConfig.count` of the eight ends of the
## four roads between blocks, drawn from a stream of its own (`[seed, "checkpoints"]`), so no other
## draw shifts. At each the road runs out of the district: the shells beside it make room and grow
## deeper, floors run on to a tunnel's closed end, and a record says where everything stands.
##
## A record is laid in its checkpoint's OWN frame: origin on the outer street's edge at the middle
## of the road's driving lanes, -y out of the district, x to the right of someone looking out
## (`frame` takes it to the layout's frame: quarter turns, never mirrored). `+x` is the side of the
## lane out of the district (traffic keeps right).

## The roads between blocks, as curb bays number roads (`DistrictCurbs.road_index`): 1 and 2 run
## along y, 5 and 6 along x. A checkpoint's `place` is twice the index here, plus the end: 0 the
## top or left one, 1 the bottom or right.
const ROADS := [1, 2, 5, 6]
## The longest vehicle's length (px), a van's; World Generation references nothing of Vehicles.
const LONGEST_VEHICLE := 260.0
## A car waits with its middle this far (px) short of the arm: half the longest vehicle, and room
## for one that stops a few px long to leave the arm's sweep clear. Either way it stands wholly in
## the checkpoint.
const CAR_STOP := LONGEST_VEHICLE * 0.5 + 25.0
## A character's radius (px); World Generation references nothing of Character.
const BODY_RADIUS := 14.0
## What a walker waiting at the gate leaves (px) between itself and what the gate sweeps.
const GATE_CLEAR := 6.0


## The checkpoints of the district of `district_seed` over `grid` (`DistrictLayout._grid`) with its
## placed `blocks`: `{ records, floors, backs }`, all in the layout's frame. `floors` are street
## pieces as `DistrictLayout.compute` describes them, each with its `place`; `backs` the rect of the
## building that closes each tunnel, in `records`' order.
static func plan(district_seed: int, grid: Dictionary, blocks: Array) -> Dictionary:
	var out := { "records": [], "floors": [], "backs": [] }
	var chosen := places(district_seed)
	if chosen.is_empty():
		return out
	var graph := DistrictWalkways.build({ "blocks": blocks }, Vector2.ZERO)
	for place: int in chosen:
		var record := _record(place, grid)
		_point(record, grid)
		_link(record, graph)
		out["records"].append(record)
		out["floors"].append_array(_floors(district_seed, record))
		out["backs"].append(_back(record))
	return out


## The places of the district of `district_seed`, ascending: the first `count` of the eight in an
## order the seed shuffles, so a higher count keeps the places of a lower one.
static func places(district_seed: int) -> Array:
	if not WorldGenCheckpointConfig.enabled:
		return []
	var order := range(ROADS.size() * 2)
	var rng := DistrictLayout.rng_keyed([district_seed, "checkpoints"])
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: int = order[i]
		order[i] = order[j]
		order[j] = held
	var out := order.slice(0, clampi(WorldGenCheckpointConfig.count, 0, order.size()))
	out.sort()
	return out


## `shells` (the ring of `DistrictLayout`: 5 x 5 cells less the middle) with those beside each
## opening of `records` narrowed to its wall faces and deepened past its tunnel. The rest are as
## they were.
static func open_ring(shells: Array, records: Array, extent: Rect2) -> Array:
	var out := shells.duplicate()
	var half_wall := WorldGenShellConfig.wall * 0.5
	for record: Dictionary in records:
		var outward: Vector2 = record["outward"]
		var opening: Rect2 = record["frame"] * Rect2(
			record["left"],
			-_deep(),
			record["right"] - record["left"],
			_deep(),
		)
		for i: int in _beside(record):
			var shell: Rect2 = out[i]
			if outward.x == 0.0:
				if shell.position.x < opening.position.x:
					shell.end.x = opening.position.x - half_wall
				else:
					shell = _from_x(shell, opening.end.x + half_wall)
				if outward.y < 0.0:
					shell = _from_y(shell, extent.position.y - _deep())
				else:
					shell.end.y = extent.end.y + _deep()
			else:
				if shell.position.y < opening.position.y:
					shell.end.y = opening.position.y - half_wall
				else:
					shell = _from_y(shell, opening.end.y + half_wall)
				if outward.x < 0.0:
					shell = _from_x(shell, extent.position.x - _deep())
				else:
					shell.end.x = extent.end.x + _deep()
			out[i] = shell
	return out


## `record`, of the layout's frame, moved by `delta` into the world, its walkers joining the streets
## at its node of `graph` (the built district's walkways, `DistrictWalkways.of`): that node to the
## bit, which the layout's moved by `delta` is not always.
static func shifted(record: Dictionary, delta: Vector2, graph: Dictionary) -> Dictionary:
	var out := record.duplicate(true)
	var frame: Transform2D = out["frame"]
	frame.origin += delta
	out["frame"] = frame
	for group: Dictionary in out["points"].values():
		for key: String in group:
			group[key] += delta
	var path := PackedVector2Array()
	for point: Vector2 in out["link"]["path"]:
		path.append(point + delta)
	var at: Vector2 = graph["nodes"][out["link"]["node"]]
	path[path.size() - 1] = at
	out["points"]["people"]["join"] = at
	out["link"]["path"] = path
	return out


## `rect` from `x` to the end it has.
static func _from_x(rect: Rect2, x: float) -> Rect2:
	return Rect2(x, rect.position.y, rect.end.x - x, rect.size.y)


## `rect` from `y` to the end it has.
static func _from_y(rect: Rect2, y: float) -> Rect2:
	return Rect2(rect.position.x, y, rect.size.x, rect.end.y - y)


## How far (px) past the street's edge the building that closes a tunnel, and the shells beside an
## opening, reach.
static func _deep() -> float:
	return (
		WorldGenCheckpointConfig.mouth_depth
		+ WorldGenCheckpointConfig.tunnel
		+ WorldGenCheckpointConfig.back
	)


## The indices, in the ring's list, of the two shells beside `record`'s opening: the cells of the
## 5 x 5 grid on its side of the ring either side of its road's middle.
static func _beside(record: Dictionary) -> Array:
	var outward: Vector2 = record["outward"]
	var k: int = record["road"] % (DistrictLayout.GRID + 1)
	var cells: Array = []
	for n: int in [k, k + 1]:
		if outward.x == 0.0:
			cells.append(Vector2i(n, 0 if outward.y < 0.0 else 4))
		else:
			cells.append(Vector2i(0 if outward.x < 0.0 else 4, n))
	return cells.map(_index)


## The place of the ring's cell `cell` (column, row) in its list: row by row, the middle 3 x 3
## left out.
static func _index(cell: Vector2i) -> int:
	var before := cell.y * 5 + cell.x
	var skipped := 0
	for row in [1, 2, 3]:
		for col in [1, 2, 3]:
			if row * 5 + col < before:
				skipped += 1
	return before - skipped


## The geometry of the checkpoint at `place` over `grid`, without its points and link.
static func _record(place: int, grid: Dictionary) -> Dictionary:
	var record := _framed(place, grid)
	record.merge(_hardware(record["half"]))
	var walk := WorldGenDistrictConfig.sidewalk
	var room := WorldGenCheckpointConfig.booth_room
	var built: Vector2 = record["built"]
	record.erase("built")
	record["left"] = built.x - walk - (room if record["side"] < 0 else 0.0)
	record["right"] = built.y + walk + (room if record["side"] > 0 else 0.0)
	return record


## Where the checkpoint at `place` stands over `grid`: `{ place, road, outward, frame, half,
## built }`, `built` the two sides of its road as built, from the middle of the driving lanes, in
## its own frame.
static func _framed(place: int, grid: Dictionary) -> Dictionary:
	var road: int = ROADS[floori(place * 0.5)]
	var along_y := road <= DistrictLayout.GRID
	var outward := (Vector2.UP if along_y else Vector2.LEFT) * (1.0 if place % 2 == 0 else -1.0)
	var axis: Dictionary = grid["across" if along_y else "down"]
	var k := road % (DistrictLayout.GRID + 1)
	var middle: float = axis["roads"][k] + axis["leads"][k] + axis["drives"][k] * 0.5
	var at: float = 0.0 if place % 2 == 0 else grid["down" if along_y else "across"]["length"]
	var right_of := Vector2(-outward.y, outward.x)
	var low: float = axis["roads"][k] - middle
	var built := Vector2(low, low + axis["widths"][k])
	if right_of.x + right_of.y < 0.0:
		built = Vector2(-built.y, -built.x)
	return {
		"place": place,
		"road": road,
		"outward": outward,
		"frame": Transform2D(
			right_of,
			-outward,
			Vector2(middle, at) if along_y else Vector2(at, middle),
		),
		"half": axis["drives"][k] * 0.5,
		"built": built,
	}


## What stands where past the driving lanes, `half` their half width: the depths, the booth and the
## gate between it and the wall, in the own frame.
static func _hardware(half: float) -> Dictionary:
	var side := WorldGenCheckpointConfig.side
	var booth := WorldGenCheckpointConfig.booth
	var inner := half + WorldGenCheckpointConfig.booth_gap
	var from := inner + booth.x
	var to := from + WorldGenCheckpointConfig.gate_width
	return {
		"side": side,
		"arm_y": -WorldGenCheckpointConfig.arm_depth,
		"mouth_y": -WorldGenCheckpointConfig.mouth_depth,
		"end_y": -(WorldGenCheckpointConfig.mouth_depth + WorldGenCheckpointConfig.tunnel),
		"line_y": -WorldGenCheckpointConfig.line_depth,
		"booth": Rect2(
			inner if side > 0 else -from,
			-(WorldGenCheckpointConfig.booth_depth + booth.y),
			booth.x,
			booth.y,
		),
		"gate": {
			"from": from if side > 0 else -to,
			"to": to if side > 0 else -from,
			"y": -WorldGenCheckpointConfig.gate_depth,
		},
	}


## Give `record` its `points`: where people and cars appear, disappear, wait and join the streets.
static func _point(record: Dictionary, grid: Dictionary) -> void:
	var frame: Transform2D = record["frame"]
	var gate: Dictionary = record["gate"]
	var door: float = (gate["from"] + gate["to"]) * 0.5
	var lane: float = record["half"] * 0.5
	var deep: float = record["mouth_y"] - WorldGenCheckpointConfig.tunnel * 0.5
	var join := _outer_middle(record["outward"], grid)
	var people := {
		"appear": Vector2(door, deep),
		"disappear": Vector2(door, deep),
		"gate_in": Vector2(door, gate["y"] - _leaf_reach() - _gate_stand()),
		"gate_out": Vector2(door, gate["y"] + _gate_stand()),
	}
	var cars := {
		"appear": Vector2(-lane, deep),
		"disappear": Vector2(lane, deep),
		"wait_in": Vector2(-lane, record["arm_y"] - CAR_STOP),
		"wait_out": Vector2(lane, record["arm_y"] + CAR_STOP),
		"join": Vector2(-lane, join),
		"leave": Vector2(lane, join),
	}
	for group: Dictionary in [people, cars]:
		for key: String in group:
			group[key] = frame * (group[key] as Vector2)
	record["points"] = { "people": people, "cars": cars }


## How far (px) past the edge of what the gate sweeps a walker waiting at it stands: the gate heeds
## anyone within `CheckpointPartConfig.sweep_margin` of its leaf and will not close on them.
static func _gate_stand() -> float:
	return CheckpointPartConfig.sweep_margin + BODY_RADIUS + GATE_CLEAR


## How far (px) out of the district the gate's leaf, as long as its opening is wide, reaches as it
## swings.
static func _leaf_reach() -> float:
	var swing := minf(CheckpointPartConfig.gate_swing, PI * 0.5)
	return WorldGenCheckpointConfig.gate_width * sin(swing)


## How far (px) past the street's edge, toward the district, the middle of the driving lanes of the
## outer road on the side `outward` lies.
static func _outer_middle(outward: Vector2, grid: Dictionary) -> float:
	var axis: Dictionary = grid["down" if outward.x == 0.0 else "across"]
	var k := 0 if outward.x + outward.y < 0.0 else DistrictLayout.GRID
	var middle: float = axis["roads"][k] + axis["leads"][k] + axis["drives"][k] * 0.5
	return middle if k == 0 else axis["length"] - middle


## Give `record` its `link`: the node of the walkway `graph` its gate's walkers reach, and their way
## there, over the outer road's crossing on the gate's side; the node is where they join the
## streets.
static func _link(record: Dictionary, graph: Dictionary) -> void:
	var frame: Transform2D = record["frame"]
	var people: Dictionary = record["points"]["people"]
	var gate_out: Vector2 = people["gate_out"]
	var node := DistrictWalkways.nearest(graph, gate_out)
	var at: Vector2 = graph["nodes"][node]
	var turn := Vector2((frame.affine_inverse() * at).x, -WorldGenDistrictConfig.walkway_inset)
	people["join"] = at
	record["link"] = { "node": node, "path": PackedVector2Array([gate_out, frame * turn, at]) }


## The street pieces of the checkpoint `record`: the driving lanes to the back of the tunnel, and
## pavement either side of them out to the walls.
static func _floors(district_seed: int, record: Dictionary) -> Array:
	var half_wall := WorldGenShellConfig.wall * 0.5
	# To the middle of the closing wall, as a room's floor runs to its walls'.
	var far: float = record["end_y"] - half_wall
	var out := _lanes(district_seed, record, far)
	var frame: Transform2D = record["frame"]
	out.append_array(_pavement(
		record,
		Vector2(record["left"] - half_wall, -record["half"]),
		far,
		frame.basis_xform(Vector2.RIGHT),
	))
	out.append_array(_pavement(
		record,
		Vector2(record["half"], record["right"] + half_wall),
		far,
		frame.basis_xform(Vector2.LEFT),
	))
	for i in out.size():
		out[i]["mark_key"] = hash([district_seed, "checkpoint", record["place"], i])
	return out


## The road floors of `record` from `far`: the stretch from the junction to the crossing in front
## of the arms, which carries both crossings, and the rest into the tunnel.
static func _lanes(district_seed: int, record: Dictionary, far: float) -> Array:
	var frame: Transform2D = record["frame"]
	var half: float = record["half"]
	var zebra := -WorldGenCheckpointConfig.zebra_depth
	var out: Array = []
	for stretch: Vector2 in [Vector2(zebra, 0.0), Vector2(far, zebra)]:
		for y: Vector2 in _cuts(stretch.x, stretch.y, WorldGenDistrictConfig.tile_max):
			var rect := Rect2(-half, y.x, half * 2.0, y.y - y.x)
			var piece := _piece(record, "street", "checkpoint_road", rect)
			piece["edges"] = [frame.basis_xform(Vector2.LEFT), frame.basis_xform(Vector2.RIGHT)]
			piece["lane"] = true
			if y.y == 0.0:
				_paint(piece, district_seed, record)
			out.append(piece)
	return out


## The pavement floors of `record` from x `span.x` to `span.y`, from `far` to the street, with a
## curb toward the lanes (`toward`) and one where it meets the outer street.
static func _pavement(record: Dictionary, span: Vector2, far: float, toward: Vector2) -> Array:
	var out: Array = []
	for y: Vector2 in _cuts(far, 0.0, WorldGenCurbConfig.lane_tile_max):
		var rect := Rect2(span.x, y.x, span.y - span.x, y.y - y.x)
		var piece := _piece(record, "sidewalk", "checkpoint_walk", rect)
		piece["edges"] = [toward]
		if y.y == 0.0:
			piece["edges"].append(-(record["outward"] as Vector2))
		out.append(piece)
	return out


## `from` to `to` cut into equal stretches none longer than `limit`: `Vector2(from, to)` each.
static func _cuts(from: float, to: float, limit: float) -> Array:
	var count := maxi(1, ceili((to - from) / limit))
	var out: Array = []
	for i in count:
		out.append(Vector2(
			lerpf(from, to, float(i) / count),
			lerpf(from, to, float(i + 1) / count),
		))
	return out


## A street piece of `record` on `rect` of its own frame.
static func _piece(record: Dictionary, kind: String, role: String, rect: Rect2) -> Dictionary:
	return {
		"kind": kind,
		"role": role,
		"rect": record["frame"] * rect,
		"block": -1,
		"edges": [],
		"lane": false,
		"crossings": [],
		"glyphs": [],
		"along_x": (record["outward"] as Vector2).x != 0.0,
		"place": record["place"],
	}


## The paint of the road `piece` between the junction and the crossing in front of the arms: the
## junction arm's crossing and lane glyph, and that crossing at its other end.
static func _paint(piece: Dictionary, district_seed: int, record: Dictionary) -> void:
	var outward: Vector2 = record["outward"]
	var reach := WorldGenDistrictConfig.crossing_reach
	var rng := DistrictLayout.rng_keyed([district_seed, "checkpoint_glyph", record["place"]])
	piece["crossings"] = [
		{ "side": -outward, "reach": reach },
		{ "side": outward, "reach": reach },
	]
	piece["glyphs"] = [{
		"side": -outward,
		"from": reach + WorldGenDistrictConfig.glyph_gap,
		"length": WorldGenDistrictConfig.glyph_length,
		"text": "%02d" % rng.randi_range(7, 49),
	}]


## The building that closes `record`'s tunnel: across the opening between the walls of the shells
## beside it, its near wall's face at `end_y`.
static func _back(record: Dictionary) -> Rect2:
	var half_wall := WorldGenShellConfig.wall * 0.5
	var near: float = record["end_y"] - half_wall
	return record["frame"] * Rect2(
		record["left"] + half_wall,
		-_deep(),
		record["right"] - record["left"] - half_wall * 2.0,
		near + _deep(),
	)
