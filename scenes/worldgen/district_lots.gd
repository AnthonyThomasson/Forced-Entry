class_name DistrictLots
## World Generation domain: the parking lots of a district, pure data from a seed, for
## `DistrictLayout`. A few blocks get one, each on its block's ground beside its tower or behind it:
## bays of three variants, an aisle and a driveway across the sidewalk to the street the lot
## borders. Every draw is from an RNG of its own (`lots`; `lot` and `lot_finish` per block), so a
## lot shifts no other draw. Tuning: `WorldGenLotConfig`.
##
## A lot's bays are straight (nose-in, 90 degrees to the aisle) or angled (45 or 60), the angle
## drawn per lot (`lot_angle`). An angled bay is the straight bay of its variant turned: a
## parallelogram whose sides run along the car's axis (perpendicular width W, side length D + W cot
## angle, W x D the straight bay) and whose back and mouth edges run along the aisle. Its nose
## leans away from the driveway (in a `b` lot, into the block from the street), so a car that
## comes in from the driveway turns in forwards. `bay_corners` is one bay's shape, for whoever lays
## bays of its own.
##
## A lot is designed in a frame of its own, `x` along the street it borders (toward +x or +y of the
## district) and `y` into the block from that street's edge of the lot, and laid into its block by
## `place`. Its `position`: `a` beside the tower along the front street, one row of nose-in bays
## behind an aisle parallel to it; `b` beside the tower, the aisle running in from the front street
## with a row either side; `c` behind the tower, as `a` but on the street behind. `side` (-1 or 1,
## along x) is the side of the tower an `a` or `b` lot stands on, and the end of the aisle a `c`
## lot's driveway is at.

const POSITIONS := ["a", "b", "c"]
const VARIANTS := ["compact", "standard", "large"]
## The angle of a straight bay to its aisle (degrees); the angled ones are 60 and 45.
const STRAIGHT := 90


## The blocks of the district of `district_seed` that get a lot, of `blocks` in all: none with lots
## off.
static func blocks_of(district_seed: int, blocks: int) -> Array:
	if not WorldGenLotConfig.enabled:
		return []
	var rng := DistrictLayout.rng_keyed([district_seed, "lots"])
	var count := rng.randi_range(WorldGenLotConfig.count.x, WorldGenLotConfig.count.y)
	return _shuffled(range(blocks), rng).slice(0, count)


## The lot of `block` of the district of `district_seed`, in its own frame: its `position`, `side`,
## `angle` of its bays to its aisle, `size` and `aisle`; `drive`, the driveway's `[x, width]` along
## the street; `rows`, each a `_row` of bays; `slide` (0 to 1), where along its street a `c` lot
## lies; `structure` and `worn`.
static func draw(district_seed: int, block: int) -> Dictionary:
	var rng := DistrictLayout.rng(district_seed, "lot", block)
	var position: String = POSITIONS[rng.randi() % POSITIONS.size()]
	var side := 1 if rng.randf() < 0.5 else -1
	var angle := _angle(district_seed, block)
	var lot := _double(rng, angle) if position == "b" else _single(rng, side, angle)
	lot["angle"] = angle
	lot["position"] = position
	lot["side"] = side
	lot["slide"] = rng.randf()
	var finish := DistrictLayout.rng(district_seed, "lot_finish", block)
	lot["structure"] = WeightedPick.pick(finish, WorldGenLotConfig.structure_weights)
	lot["worn"] = finish.randf() < WorldGenLotConfig.worn_chance
	return lot


## The angle (degrees to the aisle) of the bays of `block`'s lot: straight with `angles` off, else
## drawn from a stream of its own (`[seed, "lot_angle", block]`) by `angle_weights`.
static func _angle(district_seed: int, block: int) -> int:
	if not WorldGenLotConfig.angles:
		return STRAIGHT
	var rng := DistrictLayout.rng(district_seed, "lot_angle", block)
	return int(WeightedPick.pick(rng, WorldGenLotConfig.angle_weights))


## The corners of one bay of `variant` at `angle` to its aisle, in a frame where the aisle runs
## along +x, the bay's back edge lies on the line y = 0 from the origin and the bay stands toward
## +y (the aisle): the two back corners first (the origin, then one `W / sin angle` along +x),
## then the mouth corner beside the second and the one beside the first. `lean` (1 or -1) is the
## way along x its nose leans (toward +x for 1), away from where the cars come in. A straight bay is
## the plain rectangle.
static func bay_corners(variant: String, angle: int, lean := 1.0) -> PackedVector2Array:
	return _corners(WorldGenLotConfig.bay_sizes[variant], angle, lean)


## The unit vector a parked nose points along in the frame of `bay_corners`: toward the back
## (-y) and `lean` along x.
static func bay_facing(angle: int, lean := 1.0) -> Vector2:
	var trig := _trig(angle)
	return Vector2(lean * trig.x, -trig.y)


## The track a block needs for its tower of footprint `block.size` and its lot, if it has one (x
## across, y down): a lot beside the tower widens it along the front street, one behind it deepens
## it.
static func need(block: Dictionary) -> Vector2:
	var size: Vector2 = block["size"]
	if not block.has("lot"):
		return size
	var out: Vector2 = block["outward"]
	var flat := out.y != 0.0
	var tower := size if flat else Vector2(size.y, size.x)
	var lot: Vector2 = block["lot"]["size"]
	var gap := _gap(block)
	var both := (
		Vector2(maxf(tower.x, lot.x), tower.y + gap + lot.y)
		if block["lot"]["position"] == "c"
		else Vector2(tower.x + gap + lot.x, maxf(tower.y, lot.y))
	)
	return both if flat else Vector2(both.y, both.x)


## What of `area` (the block's tower area) is left for its tower: all of it without a lot, else all
## but the lot's strip and the tower's body clearance.
static func room_for_tower(block: Dictionary, area: Rect2) -> Rect2:
	if not block.has("lot"):
		return area
	var lot: Dictionary = block["lot"]
	var out: Vector2 = block["outward"]
	var behind: bool = lot["position"] == "c"
	var way := -out if behind else _along(out) * float(lot["side"])
	var size: Vector2 = lot["size"]
	var taken: float = (size.y if behind else size.x) + _gap(block)
	return area.grow_individual(
		-taken if way.x < 0.0 else 0.0,
		-taken if way.y < 0.0 else 0.0,
		-taken if way.x > 0.0 else 0.0,
		-taken if way.y > 0.0 else 0.0,
	)


## The lot of `block` laid into its tower area `area`, in the layout's frame: `{ block, position,
## side, angle, street, structure, worn, rect, aisle, driveway, mouth, bays, lines, slants, fence,
## lamp_edge, lamps }`. `street` is the unit vector toward the street it borders; `angle` the
## bays' to the aisle (90, 60 or 45); `bays` are `{ rect, center, facing, angle, corners, variant,
## kind, block }`: `corners` the bay's four painted corners (a parallelogram; the two on the back
## first), `rect` their bounding box, `center` the parallelogram's centre, `facing` the unit vector
## along the painted angle toward the nose; `lines` the painted lines along the aisle (the whole
## of a straight lot's) and `slants` the slanted ones, each a `PackedVector2Array([from, to])`
## centre line `line_width` wide; `fence` the runs of a fenced lot's fence and `lamp_edge` where a
## lamp-lit lot's posts stand (else none); `lamps` the lamps placed there, none yet.
static func place(block: Dictionary, area: Rect2) -> Dictionary:
	var lot: Dictionary = block["lot"]
	var out: Vector2 = block["outward"]
	var street := -out if lot["position"] == "c" else out
	var rect := _rect_in(lot, area, street)
	var turned := func(local: Rect2) -> Rect2: return _turned(local, rect, street)
	var at := func(local: Vector2) -> Vector2: return _placed(local, rect, street)
	var placed := {
		"block": block["block"],
		"position": lot["position"],
		"side": lot["side"],
		"angle": lot["angle"],
		"street": street,
		"structure": lot["structure"],
		"worn": lot["worn"],
		"rect": rect,
		"aisle": turned.call(lot["aisle"]),
	}
	placed.merge(_curb_cut(lot["drive"], turned))
	placed.merge(_painted(lot["rows"], turned, at))
	placed.merge(_finish(lot, turned))
	for bay: Dictionary in placed["bays"]:
		bay["facing"] = _along(street) * bay["facing"].x - street * bay["facing"].y
		bay["block"] = block["block"]
	return placed


## The `driveway` across the sidewalk of a lot whose driveway is `drive` (`[x, width]`), and its
## `mouth`: the driveway and `mouth_margin` either side of it.
static func _curb_cut(drive: Vector2, turned: Callable) -> Dictionary:
	var side := WorldGenDistrictConfig.sidewalk
	var margin := WorldGenLotConfig.mouth_margin
	return {
		"driveway": turned.call(Rect2(drive.x, -side, drive.y, side)),
		"mouth": turned.call(Rect2(drive.x - margin, -side, drive.y + margin * 2.0, side)),
	}


## The `bays` of `rows` and their painted `lines` and `slants`, `turned` and `at` laying a rect and
## a point of the lot's frame into the district.
static func _painted(rows: Array, turned: Callable, at: Callable) -> Dictionary:
	var bays: Array = []
	var lines: Array[Rect2] = []
	var slants: Array = []
	for row: Dictionary in rows:
		bays.append_array(_row_bays(row, at))
		var marks := _row_lines(row)
		lines.append_array(marks["lines"].map(turned))
		for segment: Array in marks["slants"]:
			slants.append(PackedVector2Array([at.call(segment[0]), at.call(segment[1])]))
	return { "bays": bays, "lines": lines, "slants": slants }


## What the lot `lot` is finished with: its `fence` runs, its `lamp_edge` and its `lamps`.
static func _finish(lot: Dictionary, turned: Callable) -> Dictionary:
	var fence: Array[Rect2] = []
	if lot["structure"] == "fence":
		fence.assign(_fence(lot).map(turned))
	var lit: bool = lot["structure"] == "lamps"
	return {
		"fence": fence,
		"lamp_edge": turned.call(_back_edge(lot)) if lit else Rect2(),
		"lamps": [],
	}


## `lot` (`place`) moved by `delta`.
static func shifted(lot: Dictionary, delta: Vector2) -> Dictionary:
	var out := lot.duplicate(true)
	for key: String in ["rect", "aisle", "driveway", "mouth"]:
		out[key] = DistrictLayout.shifted(out[key], delta)
	if (out["lamp_edge"] as Rect2).has_area():
		out["lamp_edge"] = DistrictLayout.shifted(out["lamp_edge"], delta)
	for key: String in ["lines", "fence"]:
		for i in out[key].size():
			out[key][i] = DistrictLayout.shifted(out[key][i], delta)
	for i in out["slants"].size():
		out["slants"][i] = _moved(out["slants"][i], delta)
	out["bays"] = out["bays"].map(
		func(bay: Dictionary) -> Dictionary: return shifted_bay(bay, delta),
	)
	return out


## `bay` (a lot's or a curb's) moved by `delta`.
static func shifted_bay(bay: Dictionary, delta: Vector2) -> Dictionary:
	var out := bay.duplicate()
	out["rect"] = DistrictLayout.shifted(bay["rect"], delta)
	out["center"] += delta
	out["corners"] = _moved(bay["corners"], delta)
	return out


## `points` moved by `delta`.
static func _moved(points: PackedVector2Array, delta: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point: Vector2 in points:
		out.append(point + delta)
	return out


## A lot with one row of bays behind an aisle along its street (`a`, `c`), its driveway at the
## `side` end of the aisle, its bays at `angle` to it and leaning away from the driveway.
static func _single(rng: RandomNumberGenerator, side: int, angle: int) -> Dictionary:
	var count: Vector2i = WorldGenLotConfig.bays_per_row["single"]
	var variants := _variants(rng, rng.randi_range(maxi(count.x, 3), maxi(count.y, 3)))
	var edge := WorldGenLotConfig.edge
	var aisle: float = WorldGenLotConfig.aisles[angle]
	var back := aisle + _deepest(variants, angle)
	var lean := -float(side)
	var span := _span(variants, lean, angle, back)
	var run := span.y - span.x
	var drive := WorldGenLotConfig.driveway
	return {
		"size": Vector2(run + edge * 2.0, back + edge),
		"aisle": Rect2(edge, 0.0, run, aisle),
		"drive": Vector2(edge + run - drive if side > 0 else edge, drive),
		"rows": [
			_row(
				variants,
				Transform2D(Vector2.RIGHT, Vector2.DOWN, Vector2(edge - span.x, back)),
				lean,
				angle,
			),
		],
	}


## A lot with its aisle running in from its street between two rows of bays (`b`), their bays at
## `angle` to it and leaning into the block.
static func _double(rng: RandomNumberGenerator, angle: int) -> Dictionary:
	var halves := _halves(rng)
	var variants: Array = halves[0] + halves[1]
	var edge := WorldGenLotConfig.edge
	var deep := _deepest(variants, angle)
	var aisle: float = WorldGenLotConfig.aisles[angle]
	var spans: Array = halves.map(
		func(half: Array) -> Vector2: return _span(half, 1.0, angle, deep + aisle),
	)
	var size := Vector2(
		deep * 2.0 + aisle + edge * 2.0,
		maxf(spans[0].y - spans[0].x, spans[1].y - spans[1].x) + edge * 2.0,
	)
	var drive := WorldGenLotConfig.driveway
	return {
		"size": size,
		"aisle": Rect2(edge + deep, 0.0, aisle, size.y - edge),
		"drive": Vector2((size.x - drive) * 0.5, drive),
		"rows": _double_rows(halves, spans, size.x, angle),
	}


## The variants of the two rows of a `b` lot, `[first row, second row]`.
static func _halves(rng: RandomNumberGenerator) -> Array:
	var count: Vector2i = WorldGenLotConfig.bays_per_row["double"]
	var low := maxi(count.x, 2)
	var high := maxi(count.y, 2)
	var first := rng.randi_range(low, high)
	var variants := _variants(rng, first + rng.randi_range(low, high))
	return [variants.slice(0, first), variants.slice(first)]


## The two rows of a `b` lot `width` wide: `halves` of its variants, each starting where its
## `spans` say, on its side of the aisle and leaning into the block.
static func _double_rows(halves: Array, spans: Array, width: float, angle: int) -> Array:
	var edge := WorldGenLotConfig.edge
	var left := Vector2(edge, edge - spans[0].x)
	var right := Vector2(width - edge, edge - spans[1].x)
	return [
		_row(halves[0], Transform2D(Vector2.DOWN, Vector2.LEFT, left), 1.0, angle),
		_row(halves[1], Transform2D(Vector2.DOWN, Vector2.RIGHT, right), 1.0, angle),
	]


## A row of bays of `variants` at `angle` to the aisle, side by side along `frame`'s x from its
## origin, their backs on the line through it and their noses toward its y and leaning `lean` (1 or
## -1) along its x.
static func _row(variants: Array, frame: Transform2D, lean: float, angle: int) -> Dictionary:
	return {
		"variants": variants,
		"origin": frame.origin,
		"along": frame.x,
		"back": frame.y,
		"lean": lean,
		"angle": angle,
	}


## `count` variants: one of each and the rest by their weights, in a shuffled order.
static func _variants(rng: RandomNumberGenerator, count: int) -> Array:
	var out: Array = VARIANTS.duplicate()
	while out.size() < count:
		out.append(WeightedPick.pick(rng, WorldGenLotConfig.variant_weights))
	return _shuffled(out, rng)


## `items` in an order drawn from `rng`.
static func _shuffled(items: Array, rng: RandomNumberGenerator) -> Array:
	var out := items.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Variant = out[i]
		out[i] = out[j]
		out[j] = held
	return out


## (cos, sin) of `angle` degrees, exact for a straight bay.
static func _trig(angle: int) -> Vector2:
	if angle == STRAIGHT:
		return Vector2(0.0, 1.0)
	var radians := deg_to_rad(float(angle))
	return Vector2(cos(radians), sin(radians))


## The length of the sides of a bay of `size` (width x depth when straight) at `angle`: its depth
## plus the width times the cotangent.
static func _side(size: Vector2, angle: int) -> float:
	var trig := _trig(angle)
	return size.y + size.x * trig.x / trig.y


## `_corners` of a bay of `size` at `angle`, leaning `lean`: see `bay_corners`.
static func _corners(size: Vector2, angle: int, lean: float) -> PackedVector2Array:
	var trig := _trig(angle)
	var across := Vector2(size.x / trig.y, 0.0)
	var axis := Vector2(-lean * trig.x, trig.y) * _side(size, angle)
	return PackedVector2Array([Vector2.ZERO, across, across + axis, axis])


## The longest bay of `variants` from its back to its mouth, at `angle`.
static func _deepest(variants: Array, angle: int) -> float:
	var deep := 0.0
	for variant: String in variants:
		deep = maxf(deep, _corners(WorldGenLotConfig.bay_sizes[variant], angle, 1.0)[3].y)
	return deep


## How far along a row of `variants` (from where its first bay's back starts) its bays and the
## ways out of them reach, as `Vector2(least, most)`: each bay's corners and the end of the line
## from its mouth's middle along its axis to `far`, the aisle's far edge from the backs.
static func _span(variants: Array, lean: float, angle: int, far: float) -> Vector2:
	var trig := _trig(angle)
	var axis := Vector2(-lean * trig.x, trig.y)
	var least := 0.0
	var most := 0.0
	var from := 0.0
	for variant: String in variants:
		var corners := _corners(WorldGenLotConfig.bay_sizes[variant], angle, lean)
		var mouth := (corners[2] + corners[3]) * 0.5
		var out := mouth + axis * ((far - mouth.y) / trig.y)
		for point: Vector2 in [corners[0], corners[1], corners[2], corners[3], out]:
			least = minf(least, from + point.x)
			most = maxf(most, from + point.x)
		from += corners[1].x
	return Vector2(least, most)


## Where each bay of `row` (`_row`) starts along it: `[{ variant, size, from, corners, side }]`,
## `corners` the bay's (`bay_corners`) in the frame of its own back, `side` the length of its
## sides.
static func _stalls(row: Dictionary) -> Array:
	var out: Array = []
	var from: Vector2 = row["origin"]
	for variant: String in row["variants"]:
		var size: Vector2 = WorldGenLotConfig.bay_sizes[variant]
		var corners := _corners(size, row["angle"], row["lean"])
		out.append({
			"variant": variant,
			"size": size,
			"from": from,
			"corners": corners,
			"side": _side(size, row["angle"]),
		})
		from += row["along"] * corners[1].x
	return out


## The unit vector along a bay of `row` toward its nose, in the lot's frame.
static func _nose(row: Dictionary) -> Vector2:
	var trig := _trig(row["angle"])
	return (row["along"] as Vector2) * (row["lean"] * trig.x) + (row["back"] as Vector2) * trig.y


## The bays of `row`, `at` laying each point of the lot's frame into the district, `facing` still
## in the lot's frame.
static func _row_bays(row: Dictionary, at: Callable) -> Array:
	var along: Vector2 = row["along"]
	var back: Vector2 = row["back"]
	var out: Array = []
	for stall: Dictionary in _stalls(row):
		var from: Vector2 = stall["from"]
		var corners := PackedVector2Array()
		for corner: Vector2 in stall["corners"]:
			corners.append(at.call(from + along * corner.x - back * corner.y))
		var rect := Rect2(corners[0], Vector2.ZERO)
		var middle := Vector2.ZERO
		for corner: Vector2 in corners:
			rect = rect.expand(corner)
			middle += corner * 0.25
		out.append({
			"rect": rect,
			"center": middle,
			"corners": corners,
			"facing": _nose(row),
			"angle": row["angle"],
			"variant": stall["variant"],
			"kind": "lot",
		})
	return out


## The painted lines of `row`, in the lot's frame: `{ lines, slants }`. `lines` are rects: one
## along each bay's back and, of a straight row, one between two bays (as long as the longer) and
## at each end. `slants` are `[from, to]` centre lines: of an angled row, one between two bays (as
## long as the longer) and at each end, along the bays' sides.
static func _row_lines(row: Dictionary) -> Dictionary:
	if row["angle"] == STRAIGHT:
		return { "lines": _straight_lines(row), "slants": [] }
	return _slanted_lines(row)


## The painted rects of a straight `row`.
static func _straight_lines(row: Dictionary) -> Array:
	var along: Vector2 = row["along"]
	var back: Vector2 = row["back"]
	var half := WorldGenLotConfig.line_width * 0.5
	var out: Array = []
	var last := 0.0
	var end: Vector2 = row["origin"]
	for stall: Dictionary in _stalls(row):
		var from: Vector2 = stall["from"]
		var size: Vector2 = stall["size"]
		var side := from - along * half
		out.append(_between(side, side + along * half * 2.0 - back * maxf(last, size.y)))
		var rear := from + back * half
		out.append(_between(rear, rear + along * size.x - back * half * 2.0))
		last = size.y
		end = from + along * size.x
	out.append(_between(end - along * half, end + along * half - back * last))
	return out


## The back lines of an angled `row` (rects) and the slanted lines along its bays' sides.
static func _slanted_lines(row: Dictionary) -> Dictionary:
	var axis := -_nose(row)
	var lines: Array = []
	var slants: Array = []
	var last := 0.0
	var end: Vector2 = row["origin"]
	for stall: Dictionary in _stalls(row):
		var from: Vector2 = stall["from"]
		var across: float = (stall["corners"] as PackedVector2Array)[1].x
		slants.append([from, from + axis * maxf(last, stall["side"])])
		lines.append(_rear(row, from, across))
		last = stall["side"]
		end = from + (row["along"] as Vector2) * across
	slants.append([end, end + axis * last])
	return { "lines": lines, "slants": slants }


## The line along the back of a bay of `row` `across` wide whose back starts at `from`, centred on
## the back.
static func _rear(row: Dictionary, from: Vector2, across: float) -> Rect2:
	var back: Vector2 = row["back"]
	var half := WorldGenLotConfig.line_width * 0.5
	var rear := from + back * half
	return _between(rear, rear + (row["along"] as Vector2) * across - back * half * 2.0)


## The rect with corners `a` and `b`.
static func _between(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, Vector2.ZERO).expand(b)


## The fence runs of `lot`, in its frame: along its sides that face neither its street nor its
## tower, `WorldGenLotConfig.fence_depth` deep, inside the lot's edge in its band.
static func _fence(lot: Dictionary) -> Array:
	var size: Vector2 = lot["size"]
	var deep := WorldGenLotConfig.fence_depth
	var left := Rect2(0.0, 0.0, deep, size.y)
	var right := Rect2(size.x - deep, 0.0, deep, size.y)
	if lot["position"] == "c":
		return [left, right]
	var outer: bool = lot["side"] > 0
	return [
		right if outer else left,
		Rect2(0.0 if outer else deep, size.y - deep, size.x - deep, deep),
	]


## The band along the far side of `lot` from its street, in its frame, off its bays and aisle.
static func _back_edge(lot: Dictionary) -> Rect2:
	var size: Vector2 = lot["size"]
	var edge := WorldGenLotConfig.edge
	return Rect2(edge, size.y - edge, size.x - edge * 2.0, edge)


## The rect of `lot` in the tower area `area`: against the edge on its street `street`, and along
## it at the end of its `side` (`a`, `b`) or where its `slide` puts it (`c`).
static func _rect_in(lot: Dictionary, area: Rect2, street: Vector2) -> Rect2:
	var local: Vector2 = lot["size"]
	var flat := street.y != 0.0
	var size := local if flat else Vector2(local.y, local.x)
	var along := _along(street)
	var where: float = (
		lot["slide"] if lot["position"] == "c" else (1.0 if lot["side"] > 0 else 0.0)
	)
	var spare := area.size - size
	var at := area.position + along * spare * where
	if street.x + street.y > 0.0:
		at += street.abs() * spare
	return Rect2(at, size)


## `local`, a rect in the frame of the lot lying on `rect` along the street `street`, in the
## district.
static func _turned(local: Rect2, rect: Rect2, street: Vector2) -> Rect2:
	return _between(_placed(local.position, rect, street), _placed(local.end, rect, street))


## `local`, a point in the frame of the lot lying on `rect` along the street `street`, in the
## district.
static func _placed(local: Vector2, rect: Rect2, street: Vector2) -> Vector2:
	var from := rect.position
	if street.x + street.y > 0.0:
		from += street.abs() * rect.size
	return from + _along(street) * local.x - street * local.y


## The way `x` runs in the frame of a lot on the street `street` (or of a tower facing it).
static func _along(street: Vector2) -> Vector2:
	return Vector2.RIGHT if street.y != 0.0 else Vector2.DOWN


## How far a lot keeps off its block's tower: the half of the wall outside its rooms, the podium
## band and the margin.
static func _gap(block: Dictionary) -> float:
	var wall: float = HouseSpawner.plan_of(block["plan"])["wall_thickness"]
	return wall * 0.5 + WorldGenTowerConfig.podium_depth + WorldGenTowerConfig.margin
