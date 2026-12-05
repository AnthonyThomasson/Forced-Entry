class_name DistrictCurbs
## World Generation domain: the curbside parking of a district's roads, as pure data before any
## node. Each of the eight roads draws one option from a stream of its own
## (`[seed, "curb", axis, k]`), so no other draw shifts: no parking, a parking lane on one side or
## on both, or a kerb extension on one side; a side may be parked for a loading zone besides
## (`DistrictLoading`), as a kerb extension of its own. A road with parking is built `driving_width`
## across plus a `lane` for each parked side (`WorldGenCurbConfig`); its road tile is the driving
## lanes alone, and each parked side is a floor of its own beside it: asphalt (`curb_lane`) for a
## lane, raised sidewalk (`kerb`) for an extension, with plain asphalt across a lot driveway's
## mouth. Along each parked side the seed lays curb bays in groups with gaps (`plan`): parallel bays
## of three variants, clear of the junction approach, the driveways' mouths, the towers' door zones
## and bodies; a cut-in road's groups are notches of asphalt in its kerb extension.

const NONE := "none"
const ONE := "one"
const BOTH := "both"
const CUT_IN := "cut_in"
## The axes of the roads: `across` the four met going across the district (running along y), `down`
## the four running along x. The name is part of each road's seed.
const ACROSS := "across"
const DOWN := "down"
const VARIANTS := ["compact", "standard", "large"]
## The way traffic drives in the parking lane on the side `toward` of its road (right-hand: the lane
## `StreetMarks` lays its glyphs in is the one to the right of the way to the junction), which is
## the way a vehicle parked in it faces.
const TRAFFIC := {
	Vector2.UP: Vector2.LEFT,
	Vector2.DOWN: Vector2.RIGHT,
	Vector2.LEFT: Vector2.DOWN,
	Vector2.RIGHT: Vector2.UP,
}


## The choices of all eight roads of the district of `district_seed`: `{ across, down }`, four
## each, as `choose` describes.
static func choose_all(district_seed: int) -> Dictionary:
	var picks := { ACROSS: [], DOWN: [] }
	for axis: String in picks:
		for k in DistrictLayout.GRID + 1:
			picks[axis].append(choose(district_seed, axis, k))
	return picks


## Road `k` of `axis`'s choice: `{ option, sides, lead }`: `sides` the unit vectors from the road
## toward each parked side, `lead` the px of parking before the driving lanes (on the left of a road
## along y, above one along x). An outer road (the first and last) parks on its block's side only
## and never draws `both`. Always the same two draws from the road's stream, so a seed reproduces
## the choice.
static func choose(district_seed: int, axis: String, k: int) -> Dictionary:
	if not WorldGenCurbConfig.enabled:
		return { "option": NONE, "sides": [], "lead": 0.0 }
	var before := Vector2.LEFT if axis == ACROSS else Vector2.UP
	var outer := k == 0 or k == DistrictLayout.GRID
	var rng := DistrictLayout.rng_keyed([district_seed, "curb", axis, k])
	var rows := WorldGenCurbConfig.weights.filter(
		func(row: Array) -> bool: return not (outer and row[0] == BOTH),
	)
	var option: String = WeightedPick.pick(rng, rows)
	var drawn := before if rng.randi() % 2 == 0 else -before
	var side := (-before if k == 0 else before) if outer else drawn
	var sides: Array = []
	match option:
		ONE, CUT_IN:
			sides = [side]
		BOTH:
			sides = [before, -before]
	return { "option": option, "sides": sides, "lead": _lead(sides, before) }


## The px of parking before the driving lanes of a road whose parked `sides` are given.
static func _lead(sides: Array, before: Vector2) -> float:
	return WorldGenCurbConfig.lane if sides.has(before) else 0.0


## The choice `pick` (`choose`) of a road whose side `toward` is parked as well, whatever it drew:
## `forced` lists the sides added so, each a kerb extension whatever the road drew. `before` is the
## side its parking lead lies on.
static func with_side(pick: Dictionary, toward: Vector2, before: Vector2) -> Dictionary:
	var out := pick.duplicate(true)
	out["sides"].append(toward)
	out["forced"] = pick.get("forced", []) + [toward]
	out["lead"] = _lead(out["sides"], before)
	return out


## Whether the side `toward` of a road of choice `pick` (`choose`, or `with_side`) is a kerb
## extension that bays and zones are notched into, rather than a parking lane.
static func is_cut(pick: Dictionary, toward: Vector2) -> bool:
	return pick["option"] == CUT_IN or (pick.get("forced", []) as Array).has(toward)


## The width a road built from `config` px has with choice `pick`: the driving lanes and a lane
## for each parked side, else `config`.
static func width(config: float, pick: Dictionary) -> float:
	var sides: Array = pick["sides"]
	if sides.is_empty():
		return config
	return WorldGenCurbConfig.driving_width + WorldGenCurbConfig.lane * sides.size()


## The width of the driving lanes of a road built from `config` px with choice `pick`.
static func driving(config: float, pick: Dictionary) -> float:
	return config if (pick["sides"] as Array).is_empty() else WorldGenCurbConfig.driving_width


## Every parked side of the district laid out as `grid` (`{ across, down, lots }`, its two axes,
## `DistrictLayout._axis`, and its lots), with the placed `blocks`, the lots' driveways' mouths left
## plain, round the loading `zones` (`DistrictLoading.place`: their bays keep off them), of the
## district of `district_seed`: `{ runs, bays, bands }`.
## `runs` are the floors it adds, `[{ kind, role, rect, block, beside, slot, edges, along_x,
## junction_ends, faces }]` and, on a floor that has bays, `lines` (their paint, `Rect2`s in the
## layout's frame) and on a cut-in's notch `notch`. `block` is -1 (a lane is no block's sidewalk,
## nor is its extension); `beside` is the block whose sidewalk the side borders and `slot` names the
## floor whatever the lots. `junction_ends` are the ends of the side's run along its road that lie
## at a junction (the crossing's ends). `faces` is the side of that block a kerb extension or a
## notch lies against (Vector2.ZERO for a lane). `bays` are the curb bays
## `{ rect, center, facing, angle, corners, variant, kind "curb", block, road }` (`angle` and
## `corners` as a lot's bay has them: `_lay_bays`; `road` 0 to 3 the roads along y, 4 to 7 those
## along x) and `bands` the door band of each, `Rect2`s of the sidewalk beside it; all in the
## layout's frame.
static func plan(
	district_seed: int,
	grid: Dictionary,
	blocks: Array,
	zones: Array,
) -> Dictionary:
	var across: Dictionary = grid["across"]
	var down: Dictionary = grid["down"]
	var lots: Array = grid["lots"]
	var out := { "runs": [], "bays": [], "bands": [], "sides": [] }
	var parked := false
	for axis: Dictionary in [across, down]:
		for pick: Dictionary in axis.get("curbs", []):
			parked = parked or not (pick["sides"] as Array).is_empty()
	if not parked:
		return out
	var ctx := { "seed": district_seed, "lots": lots, "towers": towers_of(blocks), "zones": zones }
	_plan_axis(across, down, true, ctx, out)
	_plan_axis(down, across, false, ctx, out)
	return out


## The parked sides of the roads of `other`, laid along `along` (one segment per block pavement of
## it): `horizontal` is along x. Each road's side draws its bays from a stream of its own.
static func _plan_axis(
	along: Dictionary,
	other: Dictionary,
	horizontal: bool,
	ctx: Dictionary,
	out: Dictionary,
) -> void:
	var picks: Array = other.get("curbs", [])
	var axis := DOWN if horizontal else ACROSS
	for k in picks.size():
		for toward: Vector2 in picks[k]["sides"]:
			var sides: Array = []
			for n in DistrictLayout.GRID:
				var side := side_of(other, k, toward, n, horizontal)
				side["pick"] = picks[k]
				side["span"] = span_of(along, n)
				side["road"] = road_index(k, horizontal)
				side["zones"] = _zones_of(side, ctx["zones"])
				sides.append(side)
			var rng := DistrictLayout.rng_keyed([ctx["seed"], "curb_bays", axis, k, toward])
			var laid := _lay(sides, ctx, rng)
			for i in sides.size():
				_publish(sides[i], laid["groups"][i], ctx["lots"], out)
			out["sides"].append(_record(sides[0], laid))


## The index of road `k` as the records have it: 0 to 3 the roads along y, 4 to 7 those along x
## (`horizontal`).
static func road_index(k: int, horizontal: bool) -> int:
	return k + (DistrictLayout.GRID + 1 if horizontal else 0)


## The ranges `Vector2(from, to)` along `side`'s segment of the zones of `zones` on it.
static func _zones_of(side: Dictionary, zones: Array) -> Array:
	return zones.filter(
		func(zone: Dictionary) -> bool:
			return zone["road"] == side["road"] and zone["block"] == side["block"],
	).map(func(zone: Dictionary) -> Vector2: return range_of(side, zone["rect"]))


## Where `rect` lies along `side`: `Vector2(from, to)`.
static func range_of(side: Dictionary, rect: Rect2) -> Vector2:
	if side["horizontal"]:
		return Vector2(rect.position.x, rect.end.x)
	return Vector2(rect.position.y, rect.end.y)


## Where block pavement `n` of `along` lies along it: `Vector2(start, length)`.
static func span_of(along: Dictionary, n: int) -> Vector2:
	var sidewalk := WorldGenDistrictConfig.sidewalk
	return Vector2(along["pavements"][n], along["lengths"][n] + sidewalk * 2.0)


## Where the parked side `toward` of road `k` of `other` lies along block track `n`: `{ horizontal,
## toward, at (its start across the road), block, k, n }`.
static func side_of(
	other: Dictionary,
	k: int,
	toward: Vector2,
	n: int,
	horizontal: bool,
) -> Dictionary:
	var before := Vector2.UP if horizontal else Vector2.LEFT
	var at: float = other["roads"][k]
	if toward != before:
		at += other["leads"][k] + other["drives"][k]
	var grid := DistrictLayout.GRID
	var near := k - 1 if toward == before else k
	return {
		"k": k,
		"n": n,
		"horizontal": horizontal,
		"toward": toward,
		"at": at,
		"block": near * grid + n if horizontal else n * grid + near,
	}


## Every tower of `blocks` (placed) as `{ body, strips }`: the rect the street furniture keeps off
## (its rooms grown by the podium band and the margin) and its doorways' strips
## (`HouseSpawner.door_zones`), in the layout's frame.
static func towers_of(blocks: Array) -> Array:
	var body := WorldGenTowerConfig.podium_depth + WorldGenTowerConfig.margin
	var out: Array = []
	for block: Dictionary in blocks:
		var corner: Vector2 = block["corner"]
		var strips: Array[Rect2] = []
		for zone: Dictionary in HouseSpawner.door_zones(
			block["plan"],
			block["tower_seed"],
			block["turn"],
		):
			strips.append(Rect2((zone["strip"] as Rect2).position + corner, zone["strip"].size))
		out.append({ "body": Rect2(corner, block["size"]).grow(body), "strips": strips })
	return out


## The groups of bays of each of `sides` (the three segments of one parked side of one road, in
## order): `{ groups, free }`, `groups` `[[{ from, to, variants }]]` per segment and `free` the
## length of each free stretch of the side, in order. One of each variant is laid where the
## stretches allow it (`fill`: the room for the variants still wanted is kept, in this stretch and
## the later ones), the variants drawn from `rng`.
static func _lay(sides: Array, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var required := VARIANTS.duplicate()
	for i in range(required.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Variant = required[i]
		required[i] = required[j]
		required[j] = held
	var stretches: Array = []
	for side: Dictionary in sides:
		stretches.append(_free(side, ctx))
	var left: Array = []
	for frees: Array in stretches:
		left.append_array(frees)
	var groups: Array = []
	var free: Array[float] = []
	for frees: Array in stretches:
		var laid: Array = []
		for stretch: Vector2 in frees:
			left.pop_front()
			laid.append_array(fill(stretch, required, rng, left))
			free.append(stretch.y - stretch.x)
		groups.append(laid)
	return { "groups": groups, "free": free }


## The record of the parked side `side` (any of its segments) laid as `laid` (`_lay`): `{ road,
## toward, free, variants }`, the lengths of its free stretches and the variant of each bay on it.
static func _record(side: Dictionary, laid: Dictionary) -> Dictionary:
	var variants: Array = []
	for groups: Array in laid["groups"]:
		for group: Dictionary in groups:
			variants.append_array(group["variants"])
	return {
		"road": side["road"],
		"toward": side["toward"],
		"free": laid["free"],
		"variants": variants,
	}


## The groups of bays laid along the free stretch `free` (`Vector2(from, to)` along the curb):
## `[{ from, to, variants }]`, each of `group_sizes` bays side by side, a gap of `gaps` between two
## groups, the whole slid along the stretch by a draw. A bay is the first of `required` (the
## variants the side still lacks: taken from it) that fits, else one drawn by `variant_weights` of
## those that fit; the stretch is filled until none does.
## The room for what `required` still holds is kept: when the variants wanted can be laid in this
## stretch and the `ahead` ones (`Vector2`s, the side's later stretches), no bay or gap is laid
## that would leave them without a place (`_placeable`, the gap at its least). So a side whose
## stretches can hold one of each variant has all three.
static func fill(
	free: Vector2,
	required: Array,
	rng: RandomNumberGenerator,
	ahead: Array = [],
) -> Array:
	var groups: Array = []
	var at := free.x
	var keep := _placeable(
		required, [Vector2(free.y - free.x, WorldGenCurbConfig.group_sizes.y)] + _fresh(ahead)
	)
	while true:
		var kept: Variant = null
		if keep:
			kept = ahead
		var variants := _group(Vector2(at, free.y), required, rng, kept)
		if variants.is_empty():
			break
		var length := 0.0
		for variant: String in variants:
			length += float(WorldGenCurbConfig.bay_lengths[variant])
		groups.append({ "from": at, "to": at + length, "variants": variants })
		at += length + _gap(free.y - at - length, required, ahead, keep, rng)
	if not groups.is_empty():
		var slide := rng.randf() * maxf(free.y - float(groups.back()["to"]), 0.0)
		for group: Dictionary in groups:
			group["from"] += slide
			group["to"] += slide
	return groups


## The variants of the group that starts at `at.x` along the stretch ending at `at.y`: a size drawn
## from `group_sizes`, more while the variants `required` still holds need the room (`_must_go_on`).
## `ahead`, the side's later stretches, null when the room for `required` is not kept (it cannot
## all be laid): then the first of `required` that fits, else one by weight.
static func _group(
	at: Vector2,
	required: Array,
	rng: RandomNumberGenerator,
	ahead: Variant,
) -> Array:
	var sizes := WorldGenCurbConfig.group_sizes
	var count := rng.randi_range(sizes.x, sizes.y)
	var variants: Array = []
	var length := 0.0
	for i in sizes.y:
		var room := at.y - at.x - length
		if i >= count and not (ahead != null and _must_go_on(required, room, ahead)):
			break
		var after: Array = []
		if ahead != null:
			after = [Vector2(0.0, sizes.y - i - 1)] + _fresh(ahead)
		var variant := _take(required, room, rng, after)
		if variant == "":
			break
		variants.append(variant)
		length += float(WorldGenCurbConfig.bay_lengths[variant])
	return variants


## Whether a group of its drawn size, with `room` left along the stretch, must take another bay:
## the variants `required` still holds would have no place if it ended here (a gap, then a group).
static func _must_go_on(required: Array, room: float, ahead: Array) -> bool:
	return not _placeable(required, [Vector2(room, 0.0)] + _fresh(ahead))


## The later stretches `ahead` as bins for `_placeable`: whole, a group of the largest size to
## start.
static func _fresh(ahead: Array) -> Array:
	return ahead.map(
		func(stretch: Vector2) -> Vector2:
			return Vector2(stretch.y - stretch.x, WorldGenCurbConfig.group_sizes.y),
	)


## The gap after a group with `room` left along its stretch: drawn from `gaps`, the least when a
## bigger one would leave the variants `required` still holds without a place.
static func _gap(
	room: float,
	required: Array,
	ahead: Array,
	keep: bool,
	rng: RandomNumberGenerator,
) -> float:
	var gaps := WorldGenCurbConfig.gaps
	var drawn := rng.randf_range(gaps.x, gaps.y)
	if not keep or required.is_empty():
		return drawn
	var bins := [Vector2(room - drawn, WorldGenCurbConfig.group_sizes.y)] + _fresh(ahead)
	if _placeable(required, bins):
		return drawn
	return gaps.x


## Whether the variants `wanted` can all be laid in `bins` (`Vector2(room left, places left in the
## group being laid)`): a bay takes its length of a bin and a place of its group, and when none is
## left a new group, after a gap of at least `gaps.x`, has the largest group's places.
static func _placeable(wanted: Array, bins: Array) -> bool:
	if wanted.is_empty():
		return true
	var length: float = WorldGenCurbConfig.bay_lengths[wanted[0]]
	var rest := wanted.slice(1)
	for i in bins.size():
		var bin: Vector2 = bins[i]
		var places := int(bin.y)
		var room := bin.x
		if places == 0:
			room -= WorldGenCurbConfig.gaps.x
			places = int(WorldGenCurbConfig.group_sizes.y)
		if room < length:
			continue
		var next := bins.duplicate()
		next[i] = Vector2(room - length, places - 1)
		if _placeable(rest, next):
			return true
	return false


## A variant that fits in `room` px: the first of `required` (taken out of it), else one drawn by
## weight; "" when none does. With `after` (the bins the rest of the stretches offer once this bay
## is laid: `_placeable`) only a variant that leaves what `required` still holds a place counts.
static func _take(
	required: Array,
	room: float,
	rng: RandomNumberGenerator,
	after: Array = [],
) -> String:
	var lengths: Dictionary = WorldGenCurbConfig.bay_lengths
	for i in required.size():
		if lengths[required[i]] <= room and _leaves(
				required, after, i, room - lengths[required[i]]):
			var variant: String = required[i]
			required.remove_at(i)
			return variant
	var fitting := (WorldGenCurbConfig.variant_weights as Array).filter(
		func(row: Array) -> bool:
			return lengths[row[0]] <= room and _leaves(required, after, -1, room - lengths[row[0]]),
	)
	return "" if fitting.is_empty() else WeightedPick.pick(rng, fitting)


## Whether what `required` holds, but for its entry `taken` (-1: none), can still be laid in the
## bins `after` once the stretch has `room` left (`_placeable`); true with no `after`.
static func _leaves(required: Array, after: Array, taken: int, room: float) -> bool:
	if after.is_empty():
		return true
	var wanted := required.duplicate()
	if taken >= 0:
		wanted.remove_at(taken)
	var bins := after.duplicate()
	bins[0] = Vector2(room, (after[0] as Vector2).y)
	return _placeable(wanted, bins)


## The stretches of `side`'s segment a bay may stand along, `[Vector2(from, to)]` in order, none
## shorter than the shortest bay: the segment less the crossing and the junction approach at each
## end and `_blocked`.
static func _free(side: Dictionary, ctx: Dictionary) -> Array:
	var span: Vector2 = side["span"]
	var cut := WorldGenDistrictConfig.crossing_reach + WorldGenCurbConfig.approach
	var hi := span.x + span.y - cut
	var shortest := minf(
		WorldGenCurbConfig.bay_lengths["compact"],
		minf(WorldGenCurbConfig.bay_lengths["standard"], WorldGenCurbConfig.bay_lengths["large"]),
	)
	var blocked := _blocked(side, ctx)
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out: Array = []
	var at := span.x + cut
	for range_: Vector2 in blocked:
		if minf(range_.x, hi) - at >= shortest:
			out.append(Vector2(at, minf(range_.x, hi)))
		at = maxf(at, range_.y)
	if hi - at >= shortest:
		out.append(Vector2(at, hi))
	return out


## What `side`'s curb may not have a bay along, `[Vector2(from, to)]` each grown by `margin`: the
## mouths of lot driveways, the loading zones, the strips of the towers' door zones across its lane,
## and where a tower's body is in a bay's door band.
static func _blocked(side: Dictionary, ctx: Dictionary) -> Array:
	var span: Vector2 = side["span"]
	var lane := lane_rect(side, span.x, span.x + span.y)
	var band := band_rect(side, span.x, span.x + span.y)
	var rects: Array[Rect2] = []
	for tower: Dictionary in ctx["towers"]:
		for strip: Rect2 in tower["strips"]:
			rects.append(strip.intersection(lane))
		rects.append((tower["body"] as Rect2).intersection(band))
	var out: Array = mouths(ctx["lots"], side) + side["zones"]
	for rect: Rect2 in rects:
		if rect.size.x > 0.5 and rect.size.y > 0.5:
			out.append(range_of(side, rect))
	var margin := WorldGenCurbConfig.margin
	return out.map(func(r: Vector2) -> Vector2: return Vector2(r.x - margin, r.y + margin))


## The rect of the parked side's lane from `a` to `b` along it.
static func lane_rect(side: Dictionary, a: float, b: float) -> Rect2:
	var at: float = side["at"]
	var lane := WorldGenCurbConfig.lane
	return Rect2(a, at, b - a, lane) if side["horizontal"] else Rect2(at, a, lane, b - a)


## The door band over the sidewalk past the parked side's lane, from `a` to `b` along it.
static func band_rect(side: Dictionary, a: float, b: float) -> Rect2:
	var depth := WorldGenCurbConfig.door_band
	var lane := lane_rect(side, a, b)
	var toward: Vector2 = side["toward"]
	if side["horizontal"]:
		var y := lane.end.y if toward.y > 0.0 else lane.position.y - depth
		return Rect2(a, y, b - a, depth)
	var x := lane.end.x if toward.x > 0.0 else lane.position.x - depth
	return Rect2(x, a, depth, b - a)


## Publish the `groups` of bays of one segment (`side`) into `out` (`plan`): its bays, their door
## bands and the floors, which hold the bays' paint.
static func _publish(side: Dictionary, groups: Array, lots: Array, out: Dictionary) -> void:
	var notch := is_cut(side["pick"], side["toward"])
	for group: Dictionary in groups:
		_lay_bays(side, group, out)
		group["lines"] = _lines(side, group, notch)
	out["runs"].append_array(_segment(side, lots, groups))


## Group `group` of `side`'s bays, added to `out`'s bays and bands.
static func _lay_bays(side: Dictionary, group: Dictionary, out: Dictionary) -> void:
	var at: float = group["from"]
	for variant: String in group["variants"]:
		var length: float = WorldGenCurbConfig.bay_lengths[variant]
		out["bays"].append(bay_record(side, at, at + length, variant, "curb"))
		out["bands"].append(band_rect(side, at, at + length))
		at += length


## The record of the bay of `variant` and `kind` from `a` to `b` along the parked `side`
## (`side_of`): `{ rect, center, facing, angle, corners, variant, kind, block, road }`. A curb
## bay's lines are square to its curb, so its `angle` is that of a straight bay (it parks parallel:
## its `facing`).
static func bay_record(
	side: Dictionary,
	a: float,
	b: float,
	variant: String,
	kind: String,
) -> Dictionary:
	var rect := lane_rect(side, a, b)
	return {
		"rect": rect,
		"center": rect.get_center(),
		"facing": TRAFFIC[side["toward"]],
		"angle": DistrictLots.STRAIGHT,
		"corners": _corners_of(rect, side["toward"]),
		"variant": variant,
		"kind": kind,
		"block": side["block"],
		"road": road_index(side["k"], side["horizontal"]),
	}


## The corners of the curb bay on `rect` whose curb lies the way `toward`, in a lot bay's order
## (`DistrictLots.bay_corners`): the two on its back, the curb, the lower along it first, then the
## road side's beside the second and beside the first.
static func _corners_of(rect: Rect2, toward: Vector2) -> PackedVector2Array:
	var along := toward.orthogonal().abs()
	var half := rect.size * 0.5
	var back := rect.get_center() + toward * half - along * half
	var run := along * rect.size
	var deep := -toward * rect.size
	return PackedVector2Array([back, back + run, back + run + deep, back + deep])


## The paint of group `group` of `side`: a line across the lane at each end of every bay (not at the
## ends of a `notch`, which its curbs close) and one along its road side (`road_line`).
static func _lines(side: Dictionary, group: Dictionary, notch: bool) -> Array[Rect2]:
	var wide := WorldGenCurbConfig.line_width
	var at: float = group["from"]
	var ends: Array[float] = [at]
	for variant: String in group["variants"]:
		at += WorldGenCurbConfig.bay_lengths[variant]
		ends.append(at)
	var lines: Array[Rect2] = []
	for i in ends.size():
		if not (notch and (i == 0 or i == ends.size() - 1)):
			lines.append(lane_rect(side, ends[i] - wide * 0.5, ends[i] + wide * 0.5))
	lines.append(road_line(side, group["from"], group["to"]))
	return lines


## The painted line along the road side of the parked side's lane from `a` to `b` along it,
## `line_width` wide, inside the lane.
static func road_line(side: Dictionary, a: float, b: float) -> Rect2:
	var wide := WorldGenCurbConfig.line_width
	var lane := lane_rect(side, a, b)
	var toward: Vector2 = side["toward"]
	# The road lies at the lower coordinates of the lane when the lane lies toward DOWN or RIGHT.
	var road_low: bool = toward.x + toward.y > 0.0
	if side["horizontal"]:
		var y := lane.position.y if road_low else lane.end.y - wide
		return Rect2(lane.position.x, y, lane.size.x, wide)
	var x := lane.position.x if road_low else lane.end.x - wide
	return Rect2(x, lane.position.y, wide, lane.size.y)


## The floors of one parked `side` (`side_of`, its `pick`, `zones` and along-`span`: `x` start, `y`
## length): a lane's one run, or a cut-in's extension in runs split by its holes (`_holes`).
static func _segment(side: Dictionary, lots: Array, groups: Array) -> Array:
	var span: Vector2 = side["span"]
	var end := span.x + span.y
	if not is_cut(side["pick"], side["toward"]):
		return [_painted(_run(side, span.x, end, false), groups)]
	var out: Array = []
	var from := span.x
	for hole: Dictionary in _holes(side, lots, groups):
		var range_: Vector2 = hole["range"]
		if range_.x - from > 0.5:
			out.append(_run(side, from, range_.x, true))
		if range_.y > range_.x:
			var run := _painted(_run(side, range_.x, range_.y, false), hole["groups"])
			if hole["notch"]:
				run["notch"] = true
				run["faces"] = -(side["toward"] as Vector2)
			out.append(run)
		from = maxf(from, range_.y)
	if end - from > 0.5:
		out.append(_run(side, from, end, true))
	return out


## What breaks the kerb extension of `side`, in order along it: `[{ range, groups, notch }]`, the
## `lots`' driveway mouths (plain asphalt across each) and the notches of asphalt its `groups` of
## bays and its zones stand in.
static func _holes(side: Dictionary, lots: Array, groups: Array) -> Array:
	var holes: Array = []
	for gap: Vector2 in mouths(lots, side):
		holes.append({ "range": gap, "groups": [], "notch": false })
	for group: Dictionary in groups:
		var range_ := Vector2(group["from"], group["to"])
		holes.append({ "range": range_, "groups": [group], "notch": true })
	for zone: Vector2 in side["zones"]:
		holes.append({ "range": zone, "groups": [], "notch": true })
	holes.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return a["range"].x < b["range"].x,
	)
	return holes


## `run` with the paint of `groups` (`lines`), when they have any.
static func _painted(run: Dictionary, groups: Array) -> Dictionary:
	var lines: Array[Rect2] = []
	for group: Dictionary in groups:
		lines.append_array(group["lines"])
	if not lines.is_empty():
		run["lines"] = lines
	return run


## One floor of a parked `side`, along from `a` to `b`: a kerb extension if `kerb`, else asphalt.
static func _run(side: Dictionary, a: float, b: float, kerb: bool) -> Dictionary:
	var span: Vector2 = side["span"]
	var horizontal: bool = side["horizontal"]
	var toward: Vector2 = side["toward"]
	var rect := lane_rect(side, a, b)
	var heads := [Vector2.LEFT, Vector2.RIGHT] if horizontal else [Vector2.UP, Vector2.DOWN]
	var ends: Array = []
	if absf(a - span.x) < 0.5:
		ends.append(heads[0])
	if absf(b - (span.x + span.y)) < 0.5:
		ends.append(heads[1])
	return {
		"kind": "sidewalk" if kerb else "street",
		"role": "kerb" if kerb else "curb_lane",
		"rect": rect,
		"block": -1,
		"beside": side["block"],
		"slot": ["curb", horizontal, side["k"], toward, side["n"], a],
		"edges": [-toward] + heads if kerb else [toward],
		"along_x": horizontal,
		"junction_ends": ends,
		"faces": -toward if kerb else Vector2.ZERO,
	}


## The along-ranges `Vector2(from, to)`, in order, of the driveway mouths (`WorldGenLotConfig`) of
## the lot of the block of `side` that borders the road its side lies on, within its span.
static func mouths(lots: Array, side: Dictionary) -> Array:
	var span: Vector2 = side["span"]
	var horizontal: bool = side["horizontal"]
	var gaps: Array = []
	for lot: Dictionary in lots:
		if lot["block"] != side["block"] or lot["street"] != -(side["toward"] as Vector2):
			continue
		var mouth: Rect2 = lot["mouth"]
		var from := mouth.position.x if horizontal else mouth.position.y
		var to := mouth.end.x if horizontal else mouth.end.y
		gaps.append(Vector2(maxf(from, span.x), minf(to, span.x + span.y)))
	return gaps
