class_name DistrictLayout
## World Generation domain: the geometry of a downtown district, worked out before anything is
## built (pure data from a seed, so a seed reproduces it). A 3 x 3 grid of blocks, one tower each:
## the centre block's tower is the house (the forced plan, else a tower plan), the rest draw tower
## plans only. Each tower is turned by the seed so its front door faces one of its block's four
## streets, and stands against that edge of its block, so its front wall sits on that street's
## sidewalk. A few blocks have a parking lot beside or behind the tower (`DistrictLots`). Each
## column of blocks is as wide as the widest of its towers and their lots, each row as deep as the
## deepest; asphalt runs between and round the blocks, with a sidewalk round each block, and one
## ring of shells stands past the outer street. Every part draws from its own RNG, `hash([seed,
## part, block])`. Positions are in the layout's own frame (the top-left of the outer street at the
## origin); DistrictSpawner shifts them so the house's front door lands on the entrance.

const GRID := 3
const HOUSE_BLOCK := 4
## Where the mark keys of the floors a district without lots has not start (a lot's, and those a
## block or road grown for one adds), past every index of its tiling.
const ADDED_MARKS := 1_000_000
## A lot lying less than this (px) past a strip of sidewalk cut apart for a notch is reached by
## the strip, so no sliver of floor is left between them.
const STRIP_JOIN := 16.0
## Where a plan's front faces after 0, 1, 2 and 3 quarter turns (`HouseSpawner`'s turn).
const FACINGS := [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]
## The four sides, up, down, left, right: the order a junction's glyphs seed their RNGs (by index),
## a sidewalk lists its curbs and `TowerDressing` walks a tower's walls. The order is part of every
## seed's district: reordering it moves the glyph numbers and the podium's pieces.
const SIDES := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
## The four sides of a block, down, up, right, left: the order `DistrictStreets` draws each side's
## RNG for its lamps and clutter, the side's index being part of the key. Reordering it moves
## every seed's lamps and clutter.
const BLOCK_SIDES := [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]
## The facings a shell's decor is turned to, down, up, left, right: a piece draws its index.
## Reordering it turns every seed's shell decor.
const DECOR_FACINGS := [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]


## The layout of the district of `district_seed` with `force_plan` ("" for none) in the centre:
## `{ blocks, lots, streets, landings, shells, extent, roads }`.
##   blocks:  per block 0 to 8 (row by row) `{ block, plan, turn, outward, tower_seed, size, front,
##            area, corner }`: its plan, its quarter turns and the way its front faces, the seed of
##            its build, its footprint, the front door from that footprint's top-left, the block's
##            tower area (the sidewalk is outside it) and the footprint's top-left; `lot`, its
##            lot's design (`DistrictLots.draw`), if it has one; and `room`, the length its track
##            was grown to along its front street, if its loading zone needed it
##            (`DistrictLoading.grow`).
##   lots:    the parking lot of each block that has one (`DistrictLots.place`), block by block.
##   streets: `{ kind, role, rect, block, edges, lane, crossings, glyphs, mark_key }` per floor,
##            none larger than `tile_max` on a side (a parked side's, and a sidewalk `strip`'s,
##            none longer than `WorldGenCurbConfig.lane_tile_max`, a junction's than
##            `junction_tile_max`): a tile of a block's sidewalk (`kind` `sidewalk`, `block` its
##            index; those wholly under the tower are left out; `strip` the sidewalk along a side
##            with notches, a floor of its own so only it is cut at their ends), of its lot (`kind`
##            and `role` `lot`) or of that lot's driveway (`kind` `sidewalk`, `role` `driveway`, no
##            curb), of a road segment between two junctions or a junction (`kind` `street`, `role`
##            `road` or `junction`, `block` -1). A road tile at a junction carries that arm's
##            `crossings` and lane `glyphs` (the marks street_marks.gd lays). A road with parking
##            has its driving lanes as its road tile and each parked side as a floor beside it
##            (`DistrictCurbs.plan`): a parking lane (`kind` `street`, `role` `curb_lane`, the
##            crossings of its junction ends, no glyph) or a kerb extension (`kind` `sidewalk`,
##            `role` `kerb`, `block` the block it borders, curbs on the sides that face asphalt, a
##            crossing entry at each junction end) with asphalt notches in it (`kind` `street`,
##            `role` `curb_lane`, `notch`, `faces` the side of its block's pavement it lies
##            against). A floor that has curb bays carries `lines`, their paint, and one a loading
##            zone lies on `zone_paint`, `{ lines, words }` (`DistrictLoading.paint`). A road tile
##            also carries `along_x`, whether its road runs along x: a wide road's tile may be wider
##            than long, so its shape does not say. `mark_key` seeds the floor's marks: its index
##            in the district without lots, so a lot reseeds no other floor (`_plain_keys`).
##   landings: the rects no lamp or clutter may stand in: each crossing and the sidewalk at both
##            ends of it.
##   shells:  the rect of each of the 16 shells, those beside a checkpoint narrowed and deepened.
##   extent:  the rect of the streets (the shells stand past it).
##   roads:   `{ across, down }`, the BUILT width of each of the eight roads: the four along y left
##            to right, the four along x top to bottom. `WorldGenDistrictConfig`'s, or for a road
##            with curbside parking its driving width and a lane per parked side.
##   curbs:   `{ across, down }`, each road as built: its `DistrictCurbs.choose`, `{ option, sides,
##            lead }`, with the front sides of blocks that need a loading zone parked besides
##            (`DistrictCurbs.with_side`: `forced`).
##   bays:    the curb bays of the parked sides (`DistrictCurbs.plan`): `{ rect, center, facing,
##            angle, corners, variant, kind "curb", block, road }`; `bay_bands` the door band of
##            each, the sidewalk past it (its keepout); `bay_sides` one `{ road, toward, free,
##            variants }` per parked side: the lengths of its free stretches and the variant of
##            each bay on it.
##   checkpoints: the security checkpoints' records; `checkpoint_floors` the street pieces that run
##            out of the district at each (each with its `place`; no part of `streets`) and
##            `checkpoint_backs` the rect of the building closing each tunnel
##            (`DistrictCheckpoints.plan`).
##   zones:   the loading zone of each block without a lot (`DistrictLoading.place`), a curb bay's
##            record with `variant` and `kind` `loading`; `zone_bands` the door band of each.
static func compute(district_seed: int, force_plan: String) -> Dictionary:
	var blocks: Array = []
	var parked := DistrictLots.blocks_of(district_seed, GRID * GRID)
	for block in GRID * GRID:
		blocks.append(_block(district_seed, force_plan, block))
		if parked.has(block):
			blocks[block]["lot"] = DistrictLots.draw(district_seed, block)
	var curbs := DistrictLoading.sided(DistrictCurbs.choose_all(district_seed), blocks)
	var grid := _grid(blocks, district_seed, curbs)
	var loading := DistrictLoading.place(grid, blocks)
	while not loading["short"].is_empty():
		DistrictLoading.grow(blocks, loading["short"], grid)
		grid = _grid(blocks, district_seed, curbs)
		loading = DistrictLoading.place(grid, blocks)
	var across: Dictionary = grid["across"]
	var down: Dictionary = grid["down"]
	var parking := DistrictCurbs.plan(district_seed, grid, blocks, loading["zones"])
	var tiles := _tiles(
		_streets(across, down, grid["lots"], parking["runs"]),
		blocks,
		district_seed,
		_plain_keys(district_seed, blocks),
	)
	DistrictLoading.paint(loading, tiles)
	var closed := {
		"blocks": blocks,
		"lots": grid["lots"],
		"streets": tiles,
		"landings": _landings(tiles),
		"shells": _shells(across, down),
		"extent": Rect2(0.0, 0.0, across["length"], down["length"]),
		"roads": { "across": across["widths"], "down": down["widths"] },
		"curbs": curbs,
		"bays": parking["bays"],
		"bay_bands": parking["bands"],
		"bay_sides": parking["sides"],
		"zones": loading["zones"],
		"zone_bands": loading["bands"],
	}
	return _opened(closed, district_seed, grid, blocks)


## `layout`, its ring closed, with the security checkpoints of `district_seed` over `grid` and
## `blocks`: their keys added, their crossings' landings and the shells beside them made room for.
static func _opened(
	layout: Dictionary,
	district_seed: int,
	grid: Dictionary,
	blocks: Array,
) -> Dictionary:
	var checkpoints := DistrictCheckpoints.plan(district_seed, grid, blocks)
	var records: Array = checkpoints["records"]
	layout["landings"].append_array(_landings(checkpoints["floors"]))
	layout["shells"] = DistrictCheckpoints.open_ring(layout["shells"], records, layout["extent"])
	layout["checkpoints"] = records
	layout["checkpoint_floors"] = checkpoints["floors"]
	layout["checkpoint_backs"] = checkpoints["backs"]
	return layout


## The grid the roads of `curbs` leave the `blocks`, each placed in it: `{ across, down, lots }`,
## the two axes (`_axis`) and the lots of the blocks that have one.
static func _grid(blocks: Array, district_seed: int, curbs: Dictionary) -> Dictionary:
	var across := _axis(
		_lengths(blocks, true),
		WorldGenDistrictConfig.road_widths_across,
		curbs[DistrictCurbs.ACROSS],
	)
	var down := _axis(
		_lengths(blocks, false),
		WorldGenDistrictConfig.road_widths_down,
		curbs[DistrictCurbs.DOWN],
	)
	var lots: Array = []
	for block: Dictionary in blocks:
		_place(block, district_seed, across, down)
		if block.has("lot"):
			lots.append(DistrictLots.place(block, block["area"]))
	return { "across": across, "down": down, "lots": lots }


## Block `block`'s plan, turn and footprint (not yet placed).
static func _block(district_seed: int, force_plan: String, block: int) -> Dictionary:
	var plans := TowerDefinitions.get_all()
	var plan_rng := rng(district_seed, "plan", block)
	var drawn: String = plans[plan_rng.randi() % plans.size()]
	var plan := force_plan if block == HOUSE_BLOCK and force_plan != "" else drawn
	var turn := rng(district_seed, "facing", block).randi() % 4
	var tower_seed := hash([district_seed, "tower", block])
	var foot := HouseSpawner.footprint(plan, tower_seed, turn)
	return {
		"block": block,
		"plan": plan,
		"turn": turn,
		"outward": FACINGS[turn],
		"tower_seed": tower_seed,
		"size": foot["size"],
		"front": foot["front"],
	}


## The RNG of `part` for `block`: `hash([seed, part, block])`.
static func rng(district_seed: int, part: String, block: int) -> RandomNumberGenerator:
	return rng_keyed([district_seed, part, block])


## The RNG seeded by `hash(key)`: every part of a district draws from one of its own, so no part
## shifts another's draws.
static func rng_keyed(key: Array) -> RandomNumberGenerator:
	var generator := RandomNumberGenerator.new()
	generator.seed = hash(key)
	return generator


## `rect` moved by `delta`.
static func shifted(rect: Rect2, delta: Vector2) -> Rect2:
	return Rect2(rect.position + delta, rect.size)


## The length of each of the three tracks along x (`across`) or y: the most a block in it needs for
## its tower and its lot, or was grown to for its loading zone (`room`, along its front street).
static func _lengths(blocks: Array, across: bool) -> Array:
	var lengths: Array = [0.0, 0.0, 0.0]
	for block: Dictionary in blocks:
		var track: int = block["block"] % GRID if across else block["block"] / GRID
		var size := DistrictLots.need(block)
		var need := size.x if across else size.y
		if across == ((block["outward"] as Vector2).y != 0.0):
			need = maxf(need, block.get("room", 0.0))
		lengths[track] = maxf(lengths[track], need)
	return lengths


## One axis of the grid: the start and built width of each of its four roads, the start of each of
## its three block pavements, and its total length. A road is its own across: its `config` width, or
## with a choice of `curbs` (`DistrictCurbs.choose`) its driving width and a lane per parked side;
## `leads` and `drives` say where its driving lanes lie in it. A pavement is its track plus a
## sidewalk each side.
static func _axis(lengths: Array, config: Array[float], curbs: Array = []) -> Dictionary:
	var side := WorldGenDistrictConfig.sidewalk
	var widths: Array[float] = []
	var leads: Array[float] = []
	var drives: Array[float] = []
	for k in config.size():
		var pick: Dictionary = (
			curbs[k]
			if k < curbs.size()
			else { "option": DistrictCurbs.NONE, "sides": [], "lead": 0.0 }
		)
		widths.append(DistrictCurbs.width(config[k], pick))
		drives.append(DistrictCurbs.driving(config[k], pick))
		leads.append(pick["lead"])
	var roads: Array = []
	var pavements: Array = []
	var at := 0.0
	for track in GRID:
		roads.append(at)
		at += widths[track]
		pavements.append(at)
		at += lengths[track] + side * 2.0
	roads.append(at)
	return {
		"roads": roads,
		"widths": widths,
		"leads": leads,
		"drives": drives,
		"curbs": curbs,
		"pavements": pavements,
		"lengths": lengths,
		"length": at + widths[GRID],
	}


## Give `block` its area and its tower's top-left corner: against the edge of the area its front
## faces, anywhere along the other, keeping off its lot if it has one.
static func _place(
	block: Dictionary,
	district_seed: int,
	across: Dictionary,
	down: Dictionary,
) -> void:
	var side := WorldGenDistrictConfig.sidewalk
	var col: int = block["block"] % GRID
	var row: int = block["block"] / GRID
	var area := Rect2(
		across["pavements"][col] + side,
		down["pavements"][row] + side,
		across["lengths"][col],
		down["lengths"][row],
	)
	var size: Vector2 = block["size"]
	var room := DistrictLots.room_for_tower(block, area)
	var slack := room.size - size
	var placing := rng(district_seed, "place", block["block"])
	var corner := room.position + Vector2(placing.randf() * slack.x, placing.randf() * slack.y)
	var out: Vector2 = block["outward"]
	if out.y > 0.0:
		corner.y = room.end.y - size.y
	elif out.y < 0.0:
		corner.y = room.position.y
	elif out.x > 0.0:
		corner.x = room.end.x - size.x
	else:
		corner.x = room.position.x
	block["area"] = area
	block["corner"] = corner


## The street floors: a sidewalk round each block (with its lot of `lots` and that lot's driveway
## cut out of it), the sixteen junctions, then the road segments between them (along x, then along
## y) and last the parked sides beside them (`runs`: `DistrictCurbs.plan`).
static func _streets(across: Dictionary, down: Dictionary, lots: Array, runs: Array) -> Array:
	var side := WorldGenDistrictConfig.sidewalk
	var streets: Array = []
	for row in GRID:
		for col in GRID:
			var rect := Rect2(
				across["pavements"][col],
				down["pavements"][row],
				across["lengths"][col] + side * 2.0,
				down["lengths"][row] + side * 2.0,
			)
			var block := row * GRID + col
			var apart := _block_pieces(rect, block, lots, _notched(block, runs))
			var pieces := _kerbed(apart, block, runs)
			streets.append_array(_slotted(pieces, block))
	for j in GRID + 1:
		for i in GRID + 1:
			var rect := Rect2(
				across["roads"][i],
				down["roads"][j],
				across["widths"][i],
				down["widths"][j],
			)
			var junction := [_piece("street", "junction", rect, -1, [])]
			streets.append_array(_slotted(junction, ["junction", i, j]))
	var roads := _roads(across, down, true) + _roads(down, across, false)
	for k in roads.size():
		streets.append_array(_slotted([roads[k]], ["road", k]))
	for run: Dictionary in runs:
		var piece := _piece(run["kind"], run["role"], run["rect"], run["block"], run["edges"])
		piece["along_x"] = run["along_x"]
		piece["junction_ends"] = run["junction_ends"]
		piece["slot"] = run["slot"]
		for key: String in ["lines", "notch", "faces"]:
			if run.has(key):
				piece[key] = run[key]
		streets.append(piece)
	return streets


## `pieces` of block `block`'s sidewalk with the curb dropped from each side a kerb extension of
## `runs` lies against along the whole of it: the extension is more sidewalk there, with its own
## curb. A notch of asphalt cut into an extension (`runs` with `notch`) leaves the sidewalk behind
## it its curb: a piece is cut at the notch's ends (`_sliced`), so the curb runs along the notch
## alone. A `strip` piece is cut at the extensions' ends too: it can reach past one where no lot
## splits it, and keeps its curb there alone.
static func _kerbed(pieces: Array, block: int, runs: Array) -> Array:
	var mine := runs.filter(
		func(run: Dictionary) -> bool: return run["role"] == "kerb" and run["beside"] == block,
	)
	if mine.is_empty():
		return pieces
	var notches := runs.filter(
		func(run: Dictionary) -> bool: return run.get("notch", false) and run["beside"] == block,
	)
	var cut: Array = []
	for piece: Dictionary in _sliced(pieces, notches):
		cut.append_array(_sliced([piece], mine) if piece.has("strip") else [piece])
	for piece: Dictionary in cut:
		piece["edges"] = piece["edges"].filter(
			func(side: Vector2) -> bool: return not _lined(piece["rect"], side, mine),
		)
	return cut


## `pieces` cut across at the ends of each of `runs` (notches, kerb extensions) that faces one of
## their sides (a side they have a curb on): the slices, each with the curbs of the sides it lies
## on.
static func _sliced(pieces: Array, runs: Array) -> Array:
	var out := pieces
	for run: Dictionary in runs:
		var next: Array = []
		for piece: Dictionary in out:
			next.append_array(_slice(piece, run))
		out = next
	return out


## `piece` cut where the run `run` begins and ends along its side, if the piece has that side's
## curb.
static func _slice(piece: Dictionary, run: Dictionary) -> Array:
	var side: Vector2 = run["faces"]
	if not (piece["edges"] as Array).has(side):
		return [piece]
	var along_x := side.y != 0.0
	var rect: Rect2 = piece["rect"]
	var from := rect.position.x if along_x else rect.position.y
	var to := rect.end.x if along_x else rect.end.y
	var span: Rect2 = run["rect"]
	var marks: Array[float] = [from]
	for at: float in [span.position.x, span.end.x] if along_x else [span.position.y, span.end.y]:
		if at > from + 0.5 and at < to - 0.5:
			marks.append(at)
	marks.append(to)
	if marks.size() == 2:
		return [piece]
	var heads := [Vector2.LEFT, Vector2.RIGHT] if along_x else [Vector2.UP, Vector2.DOWN]
	var slices: Array = []
	for i in marks.size() - 1:
		var slice := piece.duplicate(true)
		slice["rect"] = (
			Rect2(marks[i], rect.position.y, marks[i + 1] - marks[i], rect.size.y)
			if along_x
			else Rect2(rect.position.x, marks[i], rect.size.x, marks[i + 1] - marks[i])
		)
		slice["edges"] = piece["edges"].filter(
			func(edge: Vector2) -> bool:
				return (
					edge != heads[0] and edge != heads[1]
					or (edge == heads[0] and i == 0)
					or (edge == heads[1] and i == marks.size() - 2)
				),
		)
		slices.append(slice)
	return slices


## Whether the kerb extensions `runs` lying against `side` cover the whole of `rect`'s `side`.
static func _lined(rect: Rect2, side: Vector2, runs: Array) -> bool:
	var along_y := side.y == 0.0
	var at := rect.position.y if along_y else rect.position.x
	var to := rect.end.y if along_y else rect.end.x
	var reached := true
	while reached and at < to - 0.5:
		reached = false
		for run: Dictionary in runs:
			var r: Rect2 = run["rect"]
			var from := r.position.y if along_y else r.position.x
			var end := r.end.y if along_y else r.end.x
			if run["faces"] == side and from <= at + 0.5 and end > at:
				at = end
				reached = true
	return at >= to - 0.5


## `pieces`, each told its `slot`: which part of the grid it is of, the same whatever the grid's
## lengths and lots (a block's sidewalk is its index). A piece a lot made has none.
static func _slotted(pieces: Array, slot: Variant) -> Array:
	if pieces.size() == 1:
		pieces[0]["slot"] = slot
	return pieces


## `{ [slot, tx, ty]: index }` of every floor of the district of `blocks` built without lots, and
## `{ [slot]: tiles along x and y }` under the slot alone: what `_tiles` keys marks by.
static func _plain_keys(district_seed: int, blocks: Array) -> Dictionary:
	var plain: Array = []
	for block: Dictionary in blocks:
		var one := block.duplicate()
		one.erase("lot")
		one.erase("room")
		plain.append(one)
	var across := _axis(_lengths(plain, true), WorldGenDistrictConfig.road_widths_across)
	var down := _axis(_lengths(plain, false), WorldGenDistrictConfig.road_widths_down)
	for block: Dictionary in plain:
		_place(block, district_seed, across, down)
	var keys := {}
	var index := 0
	for piece: Dictionary in _streets(across, down, [], []):
		var counts := _counts(piece["rect"])
		keys[[piece["slot"]]] = counts
		for tile: Dictionary in _cut(piece, counts):
			if not _under_tower(tile, plain):
				keys[[piece["slot"], tile["at"].x, tile["at"].y]] = index
				index += 1
	return keys


## The sides of block `block`'s sidewalk a notch of `runs` is cut into, those along x first: the
## sidewalk along each is a strip of its own, so only it is cut at the notch's ends. None with
## loading zones off: no side is split.
static func _notched(block: int, runs: Array) -> Array:
	if not WorldGenCurbConfig.loading:
		return []
	var notches := runs.filter(
		func(run: Dictionary) -> bool: return run.get("notch", false) and run["beside"] == block,
	)
	return SIDES.filter(
		func(side: Vector2) -> bool:
			return notches.any(func(run: Dictionary) -> bool: return run["faces"] == side),
	)


## The pieces of block `block`'s `pavement`: a strip of sidewalk along each of the `apart` sides
## and the sidewalk of the rest, and where it has a lot of `lots`, the sidewalk round the lot and
## its driveway, the driveway (sidewalk with no curb) and the lot.
static func _block_pieces(pavement: Rect2, block: int, lots: Array, apart: Array = []) -> Array:
	var mine := lots.filter(func(one: Dictionary) -> bool: return one["block"] == block)
	var lot: Rect2 = Rect2() if mine.is_empty() else mine[0]["rect"]
	var rests := _stripped(pavement, apart, lot)
	var driveway := Rect2()
	if not mine.is_empty():
		driveway = mine[0]["driveway"]
		var around: Array = []
		for part: Rect2 in rests:
			for rest: Rect2 in _without(part, lot):
				around.append_array(_without(rest, driveway))
		rests = around
	var pieces: Array = []
	for rect: Rect2 in rests:
		var curbs := SIDES.filter(
			func(side: Vector2) -> bool: return _reaches(rect, pavement, side),
		)
		pieces.append(_piece("sidewalk", "block", rect, block, curbs))
		if curbs.any(func(side: Vector2) -> bool: return apart.has(side)):
			pieces[-1]["strip"] = true
	if not mine.is_empty():
		pieces.append(_piece("sidewalk", "driveway", driveway, block, []))
		pieces.append(_piece("lot", "lot", lot, block, []))
	return pieces


## `pavement` as a strip along each of the `apart` sides, in order, and last what is left of it. A
## strip is as deep as the sidewalk, or reaches the lot `lot` (none: no area) where that lies less
## than `STRIP_JOIN` past it.
static func _stripped(pavement: Rect2, apart: Array, lot: Rect2) -> Array:
	var out: Array = []
	var rest := pavement
	for side: Vector2 in apart:
		var depth := WorldGenDistrictConfig.sidewalk
		if lot.has_area():
			var past := pavement.end - lot.end
			if side.x + side.y < 0.0:
				past = lot.position - pavement.position
			var to_lot := past.dot(side.abs())
			if to_lot < depth + STRIP_JOIN:
				depth = to_lot
		var left := rest.grow_individual(
			-depth if side == Vector2.LEFT else 0.0,
			-depth if side == Vector2.UP else 0.0,
			-depth if side == Vector2.RIGHT else 0.0,
			-depth if side == Vector2.DOWN else 0.0,
		)
		out.append_array(_without(rest, left))
		rest = left
	out.append(rest)
	return out


## `rect` less `hole`: up to four rects, above, below, left and right of it, none a mere sliver.
static func _without(rect: Rect2, hole: Rect2) -> Array:
	if not rect.intersects(hole):
		return [rect]
	var cut := rect.intersection(hole)
	var parts := [
		Rect2(rect.position, Vector2(rect.size.x, cut.position.y - rect.position.y)),
		Rect2(rect.position.x, cut.end.y, rect.size.x, rect.end.y - cut.end.y),
		Rect2(rect.position.x, cut.position.y, cut.position.x - rect.position.x, cut.size.y),
		Rect2(cut.end.x, cut.position.y, rect.end.x - cut.end.x, cut.size.y),
	]
	return parts.filter(
		func(part: Rect2) -> bool: return part.size.x > 0.5 and part.size.y > 0.5,
	)


## Whether `rect`, part of `whole`, reaches `whole`'s edge on `side`.
static func _reaches(rect: Rect2, whole: Rect2, side: Vector2) -> bool:
	if side.x + side.y > 0.0:
		return absf((whole.end - rect.end).dot(side)) < 0.5
	return absf((whole.position - rect.position).dot(side)) < 0.5


## The road segments lying along an axis: along `along` (one per block pavement of it) on each of
## the four roads of `other`, a gutter on each side a sidewalk lies. `horizontal`: along x.
static func _roads(along: Dictionary, other: Dictionary, horizontal: bool) -> Array:
	var side := WorldGenDistrictConfig.sidewalk
	var before := Vector2.UP if horizontal else Vector2.LEFT
	var roads: Array = []
	for k in GRID + 1:
		for n in GRID:
			var start: float = along["pavements"][n]
			var length: float = along["lengths"][n] + side * 2.0
			var road: float = other["drives"][k]
			var at: float = other["roads"][k] + other["leads"][k]
			var rect := (
				Rect2(start, at, length, road) if horizontal else Rect2(at, start, road, length)
			)
			var piece := _piece("street", "road", rect, -1, _road_edges(other, k, before))
			piece["along_x"] = horizontal
			roads.append(piece)
	return roads


## The sides road `k` of axis `other` has a gutter on: a sidewalk lies there, not a parking lane
## (a kerb extension is a sidewalk).
static func _road_edges(other: Dictionary, k: int, before: Vector2) -> Array:
	var edges := _gutters(k, GRID, before, -before)
	var picks: Array = other["curbs"]
	if k >= picks.size():
		return edges
	return edges.filter(
		func(side: Vector2) -> bool:
			return not picks[k]["sides"].has(side) or DistrictCurbs.is_cut(picks[k], side),
	)


## A street piece: `edges` are the sides a curb (sidewalk) or gutter (road) runs along.
static func _piece(kind: String, role: String, rect: Rect2, block: int, edges: Array) -> Dictionary:
	return {
		"kind": kind,
		"role": role,
		"rect": rect,
		"block": block,
		"edges": edges,
		"lane": role == "road",
		"crossings": [],
		"glyphs": [],
	}


## `pieces` cut into floors of at most `tile_max` on a side. A sidewalk tile keeps the curbs of the
## sides it lies on and is left out when the tower of its block covers it; a road tile at a junction
## takes that arm's crossing and lane glyph. Each takes its `mark_key` from `keys` (`_plain_keys`).
static func _tiles(pieces: Array, blocks: Array, district_seed: int, keys: Dictionary) -> Array:
	var tiles: Array = []
	for piece: Dictionary in pieces:
		var counts := _counts(piece["rect"], _tile_limit(piece))
		for tile: Dictionary in _cut(piece, counts):
			if _under_tower(tile, blocks):
				continue
			var at: Vector2i = tile["at"]
			tile["edges"] = _kept_edges(piece["edges"], at, counts)
			tile["mark_key"] = _mark_key(tile, counts, keys, ADDED_MARKS + tiles.size())
			_mark(tile, at, counts, district_seed, keys)
			tiles.append(tile)
	return tiles


## The most a floor of `piece` may measure on a side (px): a parked side's and that of a strip of
## sidewalk behind its notches, no deeper than a lane, and with curbside parking on a junction's,
## have a limit of their own.
static func _tile_limit(piece: Dictionary) -> float:
	if piece["role"] in ["curb_lane", "kerb"] or piece.has("strip"):
		return WorldGenCurbConfig.lane_tile_max
	if piece["role"] == "junction" and WorldGenCurbConfig.enabled:
		return WorldGenDistrictConfig.junction_tile_max
	return WorldGenDistrictConfig.tile_max


## How many floors along x and y a piece on `rect` is cut into, none longer than `limit`.
static func _counts(rect: Rect2, limit := WorldGenDistrictConfig.tile_max) -> Vector2i:
	return Vector2i(
		maxi(1, ceili(rect.size.x / limit)),
		maxi(1, ceili(rect.size.y / limit)),
	)


## The `counts` floors of `piece`, row by row, each with its place `at` among them.
static func _cut(piece: Dictionary, counts: Vector2i) -> Array:
	var rect: Rect2 = piece["rect"]
	var out: Array = []
	for ty in counts.y:
		for tx in counts.x:
			var tile := piece.duplicate(true)
			tile["rect"] = Rect2(
				rect.position + rect.size * Vector2(tx, ty) / Vector2(counts),
				rect.size / Vector2(counts),
			)
			tile["at"] = Vector2i(tx, ty)
			out.append(tile)
	return out


## The mark key of `tile` of `counts`: that of its floor in the district without lots (`keys`), the
## ends of a piece to the ends of that one's; `added` for a floor that district has not. Two kinds
## of floor take a key of their place instead (`_own_key`): a parked side, which that district has
## no slot for, and a junction a wider road cuts into more floors. Neither is made with curbs off.
static func _mark_key(tile: Dictionary, counts: Vector2i, keys: Dictionary, added: int) -> int:
	if not tile.has("slot"):
		return added
	var slot: Variant = tile["slot"]
	if not keys.has([slot]):
		return _own_key(tile)
	var plain: Vector2i = keys[[slot]]
	var at: Vector2i = tile["at"]
	var x := _plain_at(at.x, counts.x, plain.x)
	var y := _plain_at(at.y, counts.y, plain.y)
	var key: Variant = keys.get([slot, x, y])
	if key != null:
		return key
	return _own_key(tile) if tile["role"] == "junction" else added


## A key from the place of `tile` alone: its slot and which of its slot's floors it is.
static func _own_key(tile: Dictionary) -> int:
	var at: Vector2i = tile["at"]
	return hash([tile["slot"], at.x, at.y])


## Which of `plain` floors along an axis floor `at` of `count` (never fewer) stands for: the last
## for the last, else the one of its own place, short of the last; -1 for none.
static func _plain_at(at: int, count: int, plain: int) -> int:
	if at == count - 1:
		return plain - 1
	return at if at < plain - 1 else -1


## Whether the sidewalk `tile` lies wholly under the tower of its block.
static func _under_tower(tile: Dictionary, blocks: Array) -> bool:
	if tile["kind"] != "sidewalk" or tile["block"] < 0:
		return false
	var block: Dictionary = blocks[tile["block"]]
	return Rect2(block["corner"], block["size"]).grow(1.0).encloses(tile["rect"])


## The sides of `edges` (of a whole piece) that tile `at` of `counts` lies on.
static func _kept_edges(edges: Array, at: Vector2i, counts: Vector2i) -> Array:
	var kept: Array = []
	for side: Vector2 in edges:
		var on_edge := (
			(side == Vector2.LEFT and at.x == 0)
			or (side == Vector2.RIGHT and at.x == counts.x - 1)
			or (side == Vector2.UP and at.y == 0)
			or (side == Vector2.DOWN and at.y == counts.y - 1)
		)
		if on_edge:
			kept.append(side)
	return kept


## Give the road tile `at` of `counts` the crossing and lane glyph of each junction it ends at, and
## a parked side's tile the crossing alone (the glyph is of a driving lane).
static func _mark(
	tile: Dictionary,
	at: Vector2i,
	counts: Vector2i,
	district_seed: int,
	keys: Dictionary,
) -> void:
	var parked: bool = tile["role"] in ["curb_lane", "kerb"]
	if tile["role"] != "road" and not parked:
		return
	var sides: Array[Vector2] = []
	if tile["along_x"]:
		if at.x == 0:
			sides.append(Vector2.LEFT)
		if at.x == counts.x - 1:
			sides.append(Vector2.RIGHT)
	else:
		if at.y == 0:
			sides.append(Vector2.UP)
		if at.y == counts.y - 1:
			sides.append(Vector2.DOWN)
	var reach := WorldGenDistrictConfig.crossing_reach
	for side: Vector2 in sides:
		if parked:
			if (tile["junction_ends"] as Array).has(side):
				tile["crossings"].append({ "side": side, "reach": reach })
			continue
		var key := _end_key(tile, counts, side, keys) * 4 + SIDES.find(side)
		var glyph_rng := rng(district_seed, "glyph", key)
		tile["crossings"].append({ "side": side, "reach": reach })
		tile["glyphs"].append({
			"side": side,
			"from": reach + WorldGenDistrictConfig.glyph_gap,
			"length": WorldGenDistrictConfig.glyph_length,
			"text": "%02d" % glyph_rng.randi_range(7, 49),
		})


## The mark key, in the district without lots, of the floor at the `side` end of the road `tile`
## (of `counts`) is of: what that end's lane glyph is drawn by. The floor keeps its own place
## across the road, so a road cut across has a key for each floor of its end.
static func _end_key(tile: Dictionary, counts: Vector2i, side: Vector2, keys: Dictionary) -> int:
	var slot: Variant = tile["slot"]
	var plain: Vector2i = keys[[slot]]
	var at: Vector2i = tile["at"]
	var end := plain - Vector2i.ONE
	var x := end.x if side == Vector2.RIGHT else 0
	var y := end.y if side == Vector2.DOWN else 0
	if side.x == 0.0:
		x = _plain_at(at.x, counts.x, plain.x)
	else:
		y = _plain_at(at.y, counts.y, plain.y)
	return keys[[slot, x, y]]


## The rects of the crossings of `tiles`, each stretched across the sidewalks at its ends.
static func _landings(tiles: Array) -> Array:
	var side := WorldGenDistrictConfig.sidewalk
	var landings: Array = []
	for tile: Dictionary in tiles:
		for crossing: Dictionary in tile["crossings"]:
			var dir: Vector2 = crossing["side"]
			var zone := _end_strip(tile["rect"], dir, crossing["reach"])
			landings.append(
				zone.grow_individual(side, 0, side, 0)
				if dir.x == 0.0
				else zone.grow_individual(0, side, 0, side)
			)
	return landings


## The strip `reach` px deep along the end of `rect` at `side`, the whole way across it.
static func _end_strip(rect: Rect2, side: Vector2, reach: float) -> Rect2:
	match side:
		Vector2.UP:
			return Rect2(rect.position, Vector2(rect.size.x, reach))
		Vector2.DOWN:
			return Rect2(Vector2(rect.position.x, rect.end.y - reach), Vector2(rect.size.x, reach))
		Vector2.LEFT:
			return Rect2(rect.position, Vector2(reach, rect.size.y))
	return Rect2(Vector2(rect.end.x - reach, rect.position.y), Vector2(reach, rect.size.y))


## The gutters of a road at road index `k` of `count` + 1 along its axis: a sidewalk lies on its
## `before` side unless it is the first road, on its `after` side unless it is the last.
static func _gutters(k: int, count: int, before: Vector2, after: Vector2) -> Array:
	var edges: Array = []
	if k > 0:
		edges.append(before)
	if k < count:
		edges.append(after)
	return edges


## The sixteen shells: the ring of cells of a 5 x 5 grid round the 3 x 3 blocks, the middle three
## on each side split at the centre of the roads between blocks and the corners
## `WorldGenShellConfig.depth` square, each shrunk by half the gap on every side.
static func _shells(across: Dictionary, down: Dictionary) -> Array:
	var depth := WorldGenShellConfig.depth
	var xs := _cuts(across, depth)
	var ys := _cuts(down, depth)
	var half := WorldGenShellConfig.gap * 0.5
	var shells: Array = []
	for row in 5:
		for col in 5:
			if row in [1, 2, 3] and col in [1, 2, 3]:
				continue
			shells.append(Rect2(
				xs[col] + half,
				ys[row] + half,
				xs[col + 1] - xs[col] - half * 2.0,
				ys[row + 1] - ys[row] - half * 2.0,
			))
	return shells


## The six cuts of an axis into the cells of the shell ring: the outer ends `depth` past the
## streets, the streets' ends and the centres of the two roads between blocks.
static func _cuts(axis: Dictionary, depth: float) -> Array:
	return [
		-depth,
		0.0,
		axis["roads"][1] + axis["widths"][1] * 0.5,
		axis["roads"][2] + axis["widths"][2] * 0.5,
		axis["length"],
		axis["length"] + depth,
	]
