class_name DistrictCurbs
## World Generation domain: the curbside parking of a district's roads, as pure data before any
## node. Each of the eight roads draws one option from a stream of its own
## (`[seed, "curb", axis, k]`), so no other draw shifts: no parking, a parking lane on one side or
## on both, or a kerb extension on one side. A road with parking is built `driving_width` across
## plus a `lane` for each parked side (`WorldGenCurbConfig`); its road tile is the driving lanes
## alone, and each parked side is a floor of its own beside it: asphalt (`curb_lane`) for a lane,
## raised sidewalk (`kerb`) for an extension, with plain asphalt across a lot driveway's mouth.

const NONE := "none"
const ONE := "one"
const BOTH := "both"
const CUT_IN := "cut_in"
## The axes of the roads: `across` the four met going across the district (running along y), `down`
## the four running along x. The name is part of each road's seed.
const ACROSS := "across"
const DOWN := "down"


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


## Every parked side of the district whose two axes are `across` and `down`
## (`DistrictLayout._axis`), as the floors it adds, `lots` (placed) leaving their driveways' mouths
## plain: `[{ kind, role, rect, block, beside, slot, edges, along_x, junction_ends, faces }]`.
## `block` is -1 (a lane is no block's sidewalk, nor is its extension); `beside` is the block whose
## sidewalk the side borders and `slot` names the floor whatever the lots. `junction_ends` are the
## ends of the side's run along its road that lie at a junction (the crossing's ends). `faces` is
## the side of that block a kerb extension lies against (Vector2.ZERO for a lane).
static func runs(across: Dictionary, down: Dictionary, lots: Array) -> Array:
	return _axis_runs(across, down, true, lots) + _axis_runs(down, across, false, lots)


## The runs along an axis: along `along` (one per block pavement of it) on each road of `other`.
## `horizontal`: along x.
static func _axis_runs(
	along: Dictionary,
	other: Dictionary,
	horizontal: bool,
	lots: Array,
) -> Array:
	var out: Array = []
	var picks: Array = other.get("curbs", [])
	for k in picks.size():
		for toward: Vector2 in picks[k]["sides"]:
			for n in DistrictLayout.GRID:
				var side := _side(other, k, toward, n, horizontal)
				side["pick"] = picks[k]
				side["span"] = _span(along, n)
				out.append_array(_segment(side, lots))
	return out


## Where block pavement `n` of `along` lies along it: `Vector2(start, length)`.
static func _span(along: Dictionary, n: int) -> Vector2:
	var sidewalk := WorldGenDistrictConfig.sidewalk
	return Vector2(along["pavements"][n], along["lengths"][n] + sidewalk * 2.0)


## Where the parked side `toward` of road `k` of `other` lies along block track `n`: `{ horizontal,
## toward, at (its start across the road), block, k, n }`.
static func _side(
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


## The floors of one parked `side` (`_side`, its `pick` and along-`span`: `x` start, `y` length): a
## lane's one run, or a cut-in's extension in runs split by the `lots`' driveway mouths with plain
## asphalt across each.
static func _segment(side: Dictionary, lots: Array) -> Array:
	var span: Vector2 = side["span"]
	var gaps: Array = []
	if side["pick"]["option"] == CUT_IN:
		gaps = _gaps(lots, side)
	var out: Array = []
	var from := span.x
	for gap: Vector2 in gaps + [Vector2(span.x + span.y, span.x + span.y)]:
		if gap.x - from > 0.5:
			out.append(_run(side, from, gap.x, side["pick"]["option"] == CUT_IN))
		if gap.y > gap.x:
			out.append(_run(side, gap.x, gap.y, false))
		from = gap.y
	return out


## One floor of a parked `side`, along from `a` to `b`: a kerb extension if `kerb`, else asphalt.
static func _run(side: Dictionary, a: float, b: float, kerb: bool) -> Dictionary:
	var span: Vector2 = side["span"]
	var horizontal: bool = side["horizontal"]
	var toward: Vector2 = side["toward"]
	var at: float = side["at"]
	var lane := WorldGenCurbConfig.lane
	var rect := Rect2(a, at, b - a, lane) if horizontal else Rect2(at, a, lane, b - a)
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
static func _gaps(lots: Array, side: Dictionary) -> Array:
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
