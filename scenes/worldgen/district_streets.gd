class_name DistrictStreets
## World Generation domain: a district's street grid. Its floors (a sidewalk round each block, the
## roads between the junctions and the junctions themselves) are laid through FloorFactory from
## `GeneralCatalog.STREET`, as a lone house's street ring is: no sound surface, on the street light
## layer, one tile grid shared so slab joints meet. Each carries its marks (seeded per piece; a
## lot's include its bay lines, a parked side's its curb bays' and loading zones' paint).

## What a sidewalk is strewn with, `[catalogue key, weight]`.
const CLUTTER := [
	["vending_machine", 1.0],
	["street_bench", 1.5],
	["street_bin", 2.0],
	["drain_grate", 1.5],
	["litter", 2.0],
]
## Two floor sides of a layout closer than this (px) are one side.
const SAME_SIDE := 0.01


## Lay the street floors of `layout` (`DistrictLayout.compute`) under `root`, shifted by `delta`
## (the lots' asphalt among them), then the checkpoints' (`checkpoint_floors`): `[{ kind, role,
## rect, node, block }]`, `rect` in world space, a checkpoint's with its `place`.
static func build(layout: Dictionary, delta: Vector2, root: Node2D, district_seed: int) -> Array:
	var origin: Vector2 = (layout["extent"] as Rect2).position + delta
	var out: Array = []
	var pieces: Array = layout["streets"] + layout["checkpoint_floors"]
	var rects := _welded(pieces, delta)
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var rect: Rect2 = rects[i]
		var definition: Dictionary = GeneralCatalog.STREET[
			"sidewalk" if piece["kind"] == "sidewalk" else "asphalt"
		].duplicate(true)
		definition["marks"] = {
			"seed": hash([district_seed, "street", piece["mark_key"]]),
			"edges": piece["edges"],
			"lane": piece["lane"],
			"crossings": piece["crossings"],
			"glyphs": piece["glyphs"],
		}
		if piece.has("along_x"):
			definition["marks"]["along_x"] = piece["along_x"]
		if piece["kind"] == "lot":
			definition["marks"]["bays"] = _bays(piece, layout["lots"], district_seed)
		elif piece.has("lines"):
			definition["marks"]["bays"] = _curb_bays(piece, district_seed)
		if piece.has("zone_paint"):
			definition["marks"]["zones"] = _zone_paint(piece)
		definition["tile_from"] = origin
		var node := FloorFactory.spawn(
			rect,
			definition,
			"%s %d" % [(piece["role"] as String).capitalize(), i],
			root,
		)
		out.append({
			"kind": piece["kind"],
			"role": piece["role"],
			"rect": rect,
			"node": node,
			"block": piece["block"],
		})
		if piece.has("place"):
			out[-1]["place"] = piece["place"]
	return out


## The rects of the floors `pieces` of a layout moved by `delta`, each where adding the move puts
## it, but that a floor another begins at reaches there (`_reaching`). Adding a size to a position
## in 32 bits, before the move and again after it, can leave a hairline between two floors that
## abut, which a point query falls through.
static func _welded(pieces: Array, delta: Vector2) -> Array:
	var across := _begins(pieces, 0, delta)
	var down := _begins(pieces, 1, delta)
	return pieces.map(
		func(piece: Dictionary) -> Rect2:
			var rect: Rect2 = piece["rect"]
			var from := Vector2(across[rect.position.x], down[rect.position.y])
			var size := rect.size
			if across.has(rect.end.x):
				size.x = _reaching(from.x, across[rect.end.x])
			if down.has(rect.end.y):
				size.y = _reaching(from.y, down[rect.end.y])
			return Rect2(from, size),
	)


## The size, as 32 bits hold it, of a floor from `from` whose far side is not short of `to`: their
## difference, and a 32-bit step more where adding that rounds short, as it can for a floor across
## the world origin, whose size is a coarser number than its sides.
static func _reaching(from: float, to: float) -> float:
	var size := PackedFloat32Array([to - from])
	if (Vector2(from, 0.0) + Vector2(size[0], 0.0)).x < to:
		var bits := size.to_byte_array()
		bits.encode_u32(0, bits.decode_u32(0) + 1)
		size = bits.to_float32_array()
	return size[0]


## `{ side: moved }` along `axis` for every side of the floors `pieces` that a floor begins at (one
## within `SAME_SIDE` of it): where that floor begins once moved by `delta`.
static func _begins(pieces: Array, axis: int, delta: Vector2) -> Dictionary:
	var sides: Array = []
	for piece: Dictionary in pieces:
		var rect: Rect2 = piece["rect"]
		sides.append([rect.position[axis], true])
		sides.append([rect.end[axis], false])
	sides.sort()
	var out := {}
	var group: Array = []
	for i in sides.size():
		group.append(sides[i])
		if i + 1 < sides.size() and sides[i + 1][0] - group[0][0] <= SAME_SIDE:
			continue
		var starts := group.filter(func(side: Array) -> bool: return side[1])
		if not starts.is_empty():
			var at: Vector2 = Vector2(starts[0][0], starts[0][0]) + delta
			for side: Array in group:
				out[side[0]] = at[axis]
		group = []
	return out


## The bay paint of the lot floor `piece` (`marks.bays`, interface 30): its lot's `lines` and
## `slants` (of `lots`) whole and the floor's corner in their frame (the floor lays the part on it),
## whether the lot is `worn` and the lot's own seed, so the lot's floors wear as one lot.
static func _bays(piece: Dictionary, lots: Array, district_seed: int) -> Dictionary:
	for lot: Dictionary in lots:
		if lot["block"] == piece["block"]:
			return {
				"lines": lot["lines"],
				"slants": lot["slants"],
				"width": WorldGenLotConfig.line_width,
				"worn": lot["worn"],
				"seed": hash([district_seed, "bays", piece["block"]]),
				"origin": (piece["rect"] as Rect2).position,
			}
	return { "lines": [], "slants": [], "worn": false }


## The bay paint of the parked side's floor `piece` (`marks.bays`, interface 30): the lines of its
## curb bays on it, fresh, and the floor's corner in their frame, each side's paint seeded by its
## slot.
static func _curb_bays(piece: Dictionary, district_seed: int) -> Dictionary:
	var rect: Rect2 = piece["rect"]
	return {
		"lines": (piece["lines"] as Array).filter(
			func(line: Rect2) -> bool: return line.intersects(rect),
		),
		"worn": false,
		"seed": hash([district_seed, "bays", "curb", piece["slot"]]),
		"origin": rect.position,
	}


## The loading zones' paint on the floor `piece` (`marks.zones`, interface 30): its `zone_paint` and
## the floor's corner in its frame.
static func _zone_paint(piece: Dictionary) -> Dictionary:
	var out: Dictionary = (piece["zone_paint"] as Dictionary).duplicate(true)
	out["origin"] = (piece["rect"] as Rect2).position
	return out


## The street lamps along the four sides of every block's sidewalk (StreetLamps, every other one a
## neon sign), their rows kept `lamp_corner_inset` from the corners, clear of the doorway zones of
## every tower, of the crossings and their landings, of the lots' driveways and mouths and of the
## curb bays and loading zones and their door bands (`taken.zones`, `taken.landings`, `taken.lots`,
## `taken.bays`). A lamp that would break a rule is dropped. Each side draws from an RNG of its own
## (`_sides`). Under a `Street Lamps` node of `root`; returns `[{ pos, node, size }]`
## (`StreetLamps.place`).
static func lamps(
	pavements: Array,
	taken: DistrictKeepouts,
	root: Node2D,
	district_seed: int,
) -> Array:
	var holder := Node2D.new()
	holder.name = "Street Lamps"
	root.add_child(holder)
	var out: Array = []
	var keepouts: Array = taken.landings + taken.lots + taken.bays
	for side: Dictionary in _sides(pavements, "lamps", district_seed):
		out.append_array(
			StreetLamps.place(holder, side["run"], taken.zones, side["rng"], keepouts),
		)
	return out


## The four sides of every block's sidewalk, block by block in the order of
## `DistrictLayout.BLOCK_SIDES`: `[{ run, rng }]`, `run` the lamp run along the side and `rng` the
## side's own RNG, `hash([seed, part, block, side index])`, `part` "lamps" or "clutter".
static func _sides(pavements: Array, part: String, district_seed: int) -> Array:
	var out: Array = []
	for block in pavements.size():
		for k in DistrictLayout.BLOCK_SIDES.size():
			out.append({
				"run": _run(pavements[block], DistrictLayout.BLOCK_SIDES[k]),
				"rng": DistrictLayout.rng_keyed([district_seed, part, block, k]),
				"block": block,
			})
	return out


## The run of lamp posts along `pavement`'s side `out`, off the corners.
static func _run(pavement: Rect2, out: Vector2) -> Dictionary:
	return StreetLamps.trim(
		StreetLamps.run_along(pavement, out),
		WorldGenDistrictConfig.lamp_corner_inset,
	)


## The sidewalk clutter (grimy steel: `StreetCatalog`) along the four sides of every block's
## sidewalk: a slot about every `clutter_every` px, its piece drawn by `CLUTTER`'s weights,
## `clutter_depth` in from the curb, its front to the street. A piece that would meet anything in
## `taken` (`DistrictKeepouts.clear`) or another piece is dropped, not moved. Each side draws from
## an RNG of its own (`_sides`). Under a `Street Clutter` node of `root`; returns
## `[{ room, key, node, block }]`.
static func clutter(
	pavements: Array,
	taken: DistrictKeepouts,
	root: Node2D,
	district_seed: int,
) -> Array:
	var holder := Node2D.new()
	holder.name = "Street Clutter"
	root.add_child(holder)
	var out: Array = []
	var placed: Array[Rect2] = []
	for side: Dictionary in _sides(pavements, "clutter", district_seed):
		for piece in _slots(side["run"], side["rng"], taken, placed, holder):
			piece["block"] = side["block"]
			out.append(piece)
	return out


## The clutter placed along `run` (a lamp run: its line is `streetlight_curb` in from the curb).
static func _slots(
	run: Dictionary,
	rng: RandomNumberGenerator,
	taken: DistrictKeepouts,
	placed: Array[Rect2],
	holder: Node2D,
) -> Array:
	var out: Array = []
	var from: Vector2 = run["a"]
	var along: Vector2 = (run["b"] - from).normalized()
	var length := from.distance_to(run["b"])
	var t := rng.randf_range(0.0, WorldGenDistrictConfig.clutter_every * 0.5)
	while t < length:
		var key: String = WeightedPick.pick(rng, CLUTTER)
		var spot := _spot(key, from + along * t, run["facing"])
		t += WorldGenDistrictConfig.clutter_every + rng.randf_range(
			-WorldGenDistrictConfig.clutter_jitter,
			WorldGenDistrictConfig.clutter_jitter,
		)
		if not taken.clear(spot["rect"]) or _meets(spot["rect"], placed):
			continue
		placed.append(spot["rect"])
		var node := ObjectFactory.spawn(
			ObjectDefinitions.get_definition(key),
			spot["at"],
			holder,
			{ "facing": run["facing"], "rotated": spot["turned"] },
		)
		out.append({ "room": "", "key": key, "node": node })
	return out


## Where clutter `key` stands for the run point `on` (on the posts' line), its front toward
## `facing`: `{ at, rect, turned }`, the piece `clutter_depth` px in from the curb, its footprint
## turned when it faces east or west.
static func _spot(key: String, on: Vector2, facing: Vector2) -> Dictionary:
	var size: Vector2 = ObjectDefinitions.get_definition(key)["size"]
	var turned := facing.x != 0.0
	size = Vector2(size.y, size.x) if turned else size
	# The posts' line is `streetlight_curb` in from the curb: the clutter stands further in.
	var inward := WorldGenDistrictConfig.clutter_depth - WorldGenStreetConfig.streetlight_curb
	var at := on - facing * inward
	return { "at": at, "rect": Rect2(at - size * 0.5, size), "turned": turned }


## Whether `rect`, grown by `clutter_gap`, meets any of the `placed` clutter.
static func _meets(rect: Rect2, placed: Array[Rect2]) -> bool:
	var spaced := rect.grow(WorldGenDistrictConfig.clutter_gap)
	return placed.any(func(other: Rect2) -> bool: return spaced.intersects(other))
