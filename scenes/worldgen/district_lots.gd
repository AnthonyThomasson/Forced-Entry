class_name DistrictLots
## World Generation domain: the parking lots of a district, pure data from a seed, for
## `DistrictLayout`. A few blocks get one, each on its block's ground beside its tower or behind it:
## bays of three variants, an aisle and a driveway across the sidewalk to the street the lot
## borders. Every draw is from an RNG of its own (`lots`; `lot` and `lot_finish` per block), so a
## lot shifts no other draw. Tuning: `WorldGenLotConfig`.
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
## How deep (px) a fence run is: the fence piece's depth.
const FENCE_DEEP := 10.0


## The blocks of the district of `district_seed` that get a lot, of `blocks` in all: none with lots
## off.
static func blocks_of(district_seed: int, blocks: int) -> Array:
	if not WorldGenLotConfig.enabled:
		return []
	var rng := DistrictLayout.rng_keyed([district_seed, "lots"])
	var count := rng.randi_range(WorldGenLotConfig.count_min, WorldGenLotConfig.count_max)
	return _shuffled(range(blocks), rng).slice(0, count)


## The lot of `block` of the district of `district_seed`, in its own frame: its `position`, `side`,
## `size` and `aisle`; `drive`, the driveway's `[x, width]` along the street; `rows`, each a `_row`
## of bays; `slide` (0 to 1), where along its street a `c` lot lies; `structure` and `worn`.
static func draw(district_seed: int, block: int) -> Dictionary:
	var rng := DistrictLayout.rng(district_seed, "lot", block)
	var position: String = POSITIONS[rng.randi() % POSITIONS.size()]
	var side := 1 if rng.randf() < 0.5 else -1
	var lot := _double(rng) if position == "b" else _single(rng, side)
	lot["position"] = position
	lot["side"] = side
	lot["slide"] = rng.randf()
	var finish := DistrictLayout.rng(district_seed, "lot_finish", block)
	lot["structure"] = WeightedPick.pick(finish, WorldGenLotConfig.structure_weights)
	lot["worn"] = finish.randf() < WorldGenLotConfig.worn_chance
	return lot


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
## side, street, structure, worn, rect, aisle, driveway, mouth, bays, lines, fence, lamp_edge,
## lamps }`. `street` is the unit vector toward the street it borders; `bays` are `{ rect, center,
## facing, variant, kind, block }`; `lines` the bays' painted lines; `fence` the runs of a fenced
## lot's fence and `lamp_edge` where a lamp-lit lot's posts stand (else none); `lamps` the lamps
## placed there, none yet.
static func place(block: Dictionary, area: Rect2) -> Dictionary:
	var lot: Dictionary = block["lot"]
	var out: Vector2 = block["outward"]
	var street := -out if lot["position"] == "c" else out
	var rect := _rect_in(lot, area, street)
	var turned := func(local: Rect2) -> Rect2: return _turned(local, rect, street)
	var placed := {
		"block": block["block"],
		"position": lot["position"],
		"side": lot["side"],
		"street": street,
		"structure": lot["structure"],
		"worn": lot["worn"],
		"rect": rect,
		"aisle": turned.call(lot["aisle"]),
	}
	placed.merge(_curb_cut(lot["drive"], turned))
	placed.merge(_painted(lot["rows"], turned))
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


## The `bays` of `rows` and their painted `lines`, `turned` laying each into the district.
static func _painted(rows: Array, turned: Callable) -> Dictionary:
	var bays: Array = []
	var lines: Array[Rect2] = []
	for row: Dictionary in rows:
		bays.append_array(_row_bays(row, turned))
		lines.append_array(_row_lines(row).map(turned))
	return { "bays": bays, "lines": lines }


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
	for bay: Dictionary in out["bays"]:
		bay["rect"] = DistrictLayout.shifted(bay["rect"], delta)
		bay["center"] += delta
	return out


## A lot with one row of bays behind an aisle along its street (`a`, `c`), its driveway at the
## `side` end of the aisle.
static func _single(rng: RandomNumberGenerator, side: int) -> Dictionary:
	var count: Vector2i = WorldGenLotConfig.bays_per_row["single"]
	var variants := _variants(rng, rng.randi_range(maxi(count.x, 3), maxi(count.y, 3)))
	var edge := WorldGenLotConfig.edge
	var aisle := WorldGenLotConfig.aisle
	var back := aisle + _deepest(variants)
	var run := _run(variants)
	var drive := WorldGenLotConfig.driveway
	return {
		"size": Vector2(run + edge * 2.0, back + edge),
		"aisle": Rect2(edge, 0.0, run, aisle),
		"drive": Vector2(edge + run - drive if side > 0 else edge, drive),
		"rows": [_row(variants, Vector2(edge, back), Vector2.RIGHT, Vector2.DOWN)],
	}


## A lot with its aisle running in from its street between two rows of bays (`b`).
static func _double(rng: RandomNumberGenerator) -> Dictionary:
	var count: Vector2i = WorldGenLotConfig.bays_per_row["double"]
	var low := maxi(count.x, 2)
	var high := maxi(count.y, 2)
	var first := rng.randi_range(low, high)
	var variants := _variants(rng, first + rng.randi_range(low, high))
	var halves := [variants.slice(0, first), variants.slice(first)]
	var edge := WorldGenLotConfig.edge
	var deep := _deepest(variants)
	var size := Vector2(
		deep * 2.0 + WorldGenLotConfig.aisle + edge * 2.0,
		maxf(_run(halves[0]), _run(halves[1])) + edge * 2.0,
	)
	var drive := WorldGenLotConfig.driveway
	return {
		"size": size,
		"aisle": Rect2(edge + deep, 0.0, WorldGenLotConfig.aisle, size.y - edge),
		"drive": Vector2((size.x - drive) * 0.5, drive),
		"rows": [
			_row(halves[0], Vector2(edge, edge), Vector2.DOWN, Vector2.LEFT),
			_row(halves[1], Vector2(size.x - edge, edge), Vector2.DOWN, Vector2.RIGHT),
		],
	}


## A row of bays of `variants`, side by side from `origin` along `along`, their backs on the line
## through it and their noses toward `back`.
static func _row(variants: Array, origin: Vector2, along: Vector2, back: Vector2) -> Dictionary:
	return { "variants": variants, "origin": origin, "along": along, "back": back }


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


## The room a row of `variants` takes side by side.
static func _run(variants: Array) -> float:
	var sum := 0.0
	for variant: String in variants:
		sum += (WorldGenLotConfig.bay_sizes[variant] as Vector2).x
	return sum


## The longest bay of `variants`.
static func _deepest(variants: Array) -> float:
	var deep := 0.0
	for variant: String in variants:
		deep = maxf(deep, (WorldGenLotConfig.bay_sizes[variant] as Vector2).y)
	return deep


## Where each bay of `row` (`_row`) starts along it: `[{ variant, size, from }]`.
static func _stalls(row: Dictionary) -> Array:
	var out: Array = []
	var from: Vector2 = row["origin"]
	for variant: String in row["variants"]:
		var size: Vector2 = WorldGenLotConfig.bay_sizes[variant]
		out.append({ "variant": variant, "size": size, "from": from })
		from += row["along"] * size.x
	return out


## The bays of `row`, `turned` laying each into the district, `facing` still in the lot's frame.
static func _row_bays(row: Dictionary, turned: Callable) -> Array:
	var along: Vector2 = row["along"]
	var back: Vector2 = row["back"]
	var out: Array = []
	for stall: Dictionary in _stalls(row):
		var from: Vector2 = stall["from"]
		var size: Vector2 = stall["size"]
		var rect: Rect2 = turned.call(_between(from, from + along * size.x - back * size.y))
		out.append({
			"rect": rect,
			"center": rect.get_center(),
			"facing": back,
			"variant": stall["variant"],
			"kind": "lot",
		})
	return out


## The painted lines of `row`, in the lot's frame: one between two bays (as long as the longer) and
## at each end, and one along each bay's back.
static func _row_lines(row: Dictionary) -> Array:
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


## The rect with corners `a` and `b`.
static func _between(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, Vector2.ZERO).expand(b)


## The fence runs of `lot`, in its frame: along its sides that face neither its street nor its
## tower, `FENCE_DEEP` deep, inside the lot's edge in its band.
static func _fence(lot: Dictionary) -> Array:
	var size: Vector2 = lot["size"]
	var deep := FENCE_DEEP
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
	var along := _along(street)
	var from := rect.position
	if street.x + street.y > 0.0:
		from += street.abs() * rect.size
	var a := from + along * local.position.x - street * local.position.y
	var b := from + along * local.end.x - street * local.end.y
	return _between(a, b)


## The way `x` runs in the frame of a lot on the street `street` (or of a tower facing it).
static func _along(street: Vector2) -> Vector2:
	return Vector2.RIGHT if street.y != 0.0 else Vector2.DOWN


## How far a lot keeps off its block's tower: the half of the wall outside its rooms, the podium
## band and the margin.
static func _gap(block: Dictionary) -> float:
	var wall: float = HouseSpawner.plan_of(block["plan"])["wall_thickness"]
	return wall * 0.5 + WorldGenTowerConfig.podium_depth + WorldGenTowerConfig.margin
