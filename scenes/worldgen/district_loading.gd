class_name DistrictLoading
## World Generation domain: the loading zones of a district, as pure data before any node. Every
## block without a parking lot has one: `WorldGenCurbConfig.loading_length` of the lane at the curb
## of the street its tower's front door faces. It keeps `margin` off every tower's door strips,
## every crossing and landing and every lot mouth, and may reach into the junction approach. Where
## that side of its road parks nothing the side is parked for it, as a kerb extension the zone is
## notched into, and a block without the room beside its door grows along that street until a zone
## fits. Its paint (`paint`: a yellow outline and the `WORD`) is data on the floors it lies on:
## nothing here draws.

const KIND := "loading"
## The word painted in every zone.
const WORD := "LOADING"
## A block without room for its zone grows its track along its front street by this much (px) at a
## time. Each step adds as much curb beside its door, so a zone fits after a few.
const GROWTH := 40.0


## The roads' choices `curbs` (`DistrictCurbs.choose_all`) as they are built for the zones of
## `blocks`: the front side of every block that gets one is parked (`DistrictCurbs.with_side`).
static func sided(curbs: Dictionary, blocks: Array) -> Dictionary:
	var out := curbs.duplicate(true)
	for block: Dictionary in _served(blocks):
		var front := _front_side(block)
		var pick: Dictionary = out[front["axis"]][front["k"]]
		if not (pick["sides"] as Array).has(front["toward"]):
			var before := Vector2.UP if front["horizontal"] else Vector2.LEFT
			out[front["axis"]][front["k"]] = DistrictCurbs.with_side(pick, front["toward"], before)
	return out


## The zones of the `blocks` placed in `grid` (`{ across, down, lots }`):
## `{ zones, bands, outlines, short }`. `zones` are
## `{ rect, center, facing, angle, corners, variant, kind "loading", block, road }`
## (a curb bay's record), block by block, `bands` the door band of each, `outlines` the painted
## lines of each (`_outline`) and `short` the blocks that have no room for theirs; all in the
## layout's frame.
static func place(grid: Dictionary, blocks: Array) -> Dictionary:
	var out := { "zones": [], "bands": [], "outlines": [], "short": [] }
	var served := _served(blocks)
	if served.is_empty():
		return out
	var towers := DistrictCurbs.towers_of(blocks)
	for block: Dictionary in served:
		var side := _side(grid, block)
		var door := DistrictCurbs.range_of(side, _front_strip(block))
		var from: Variant = _spot(side, door, _stretches(side, grid["lots"], towers, door))
		if from == null:
			out["short"].append(block["block"])
			continue
		var to: float = from + WorldGenCurbConfig.loading_length
		out["zones"].append(_zone(side, from, to))
		out["bands"].append(DistrictCurbs.band_rect(side, from, to))
		out["outlines"].append(_outline(side, from, to))
	return out


## Put the paint of the zones `placed` (`place`) on the floors `tiles` of the layout: each floor of
## parked asphalt a zone lies on gets `zone_paint`, `{ lines, words }`: the lines of the outlines
## that cross it, and, on the floor that holds most of a zone and so its middle, the zone's word
## `{ at, text, facing }`, laid whole whether or not the floor ends under it.
static func paint(placed: Dictionary, tiles: Array) -> void:
	for i in placed["zones"].size():
		var zone: Dictionary = placed["zones"][i]
		var rect: Rect2 = zone["rect"]
		var most := {}
		for tile: Dictionary in tiles:
			if tile["role"] != "curb_lane" or not rect.intersects(tile["rect"]):
				continue
			_paint_of(tile)["lines"].append_array(
				placed["outlines"][i].filter(
					func(line: Rect2) -> bool: return line.intersects(tile["rect"]),
				),
			)
			if most.is_empty() or _shared(rect, tile) > _shared(rect, most):
				most = tile
		if not most.is_empty():
			_paint_of(most)["words"].append(
				{ "at": zone["center"], "text": WORD, "facing": zone["facing"] },
			)


## The `zone_paint` of the floor `tile`, made if it has none.
static func _paint_of(tile: Dictionary) -> Dictionary:
	return tile.get_or_add("zone_paint", { "lines": [], "words": [] })


## The area of `rect` on the floor `tile`.
static func _shared(rect: Rect2, tile: Dictionary) -> float:
	return rect.intersection(tile["rect"]).get_area()


## The lines painted round the zone from `from` to `to` along `side`, `line_width` wide and inside
## it: one across the lane at each end and one along its road side; none along its curb.
static func _outline(side: Dictionary, from: float, to: float) -> Array[Rect2]:
	var wide := WorldGenCurbConfig.line_width
	return [
		DistrictCurbs.lane_rect(side, from, from + wide),
		DistrictCurbs.lane_rect(side, to - wide, to),
		DistrictCurbs.road_line(side, from, to),
	]


## Grow each of the `short` blocks of `blocks` placed in `grid` along its front street: its track
## there is to be `GROWTH` longer (`room`).
static func grow(blocks: Array, short: Array, grid: Dictionary) -> void:
	for i: int in short:
		var front := _front_side(blocks[i])
		var along: Dictionary = grid["across" if front["horizontal"] else "down"]
		blocks[i]["room"] = along["lengths"][front["n"]] + GROWTH


## The blocks of `blocks` that get a zone: each without a lot, none without loading zones or
## curbside parking.
static func _served(blocks: Array) -> Array:
	if not (WorldGenCurbConfig.enabled and WorldGenCurbConfig.loading):
		return []
	return blocks.filter(func(block: Dictionary) -> bool: return not block.has("lot"))


## The road side the zone of `block` lies on: `{ axis, k, toward, n, horizontal }`, road `k` of
## `axis`, its side `toward` the block, along block track `n`; `horizontal` for a road along x.
static func _front_side(block: Dictionary) -> Dictionary:
	var out: Vector2 = block["outward"]
	var horizontal := out.y != 0.0
	var col: int = block["block"] % DistrictLayout.GRID
	var row: int = block["block"] / DistrictLayout.GRID
	var k := row if horizontal else col
	if out.x + out.y > 0.0:
		k += 1
	return {
		"axis": DistrictCurbs.DOWN if horizontal else DistrictCurbs.ACROSS,
		"k": k,
		"toward": -out,
		"n": col if horizontal else row,
		"horizontal": horizontal,
	}


## The parked side in `grid` the zone of `block` lies on (`DistrictCurbs.side_of`), with its `span`
## along the block's pavement.
static func _side(grid: Dictionary, block: Dictionary) -> Dictionary:
	var front := _front_side(block)
	var horizontal: bool = front["horizontal"]
	var along: Dictionary = grid["across" if horizontal else "down"]
	var other: Dictionary = grid["down" if horizontal else "across"]
	var side := DistrictCurbs.side_of(other, front["k"], front["toward"], front["n"], horizontal)
	side["span"] = DistrictCurbs.span_of(along, front["n"])
	return side


## The stretches of `side`'s segment a zone may stand along, `[Vector2(from, to)]` in order, each
## long enough for one: the segment less its ends (a crossing's reach, or the sidewalk's depth the
## landing of the other road's crossing runs along it) and what comes within `margin` of its lane,
## each grown by `margin`: the strips of every tower's door zones, the mouths of `lots` and the
## block's front door at `door` (`Vector2(from, to)` along the curb), whether or not its strip is
## tuned long enough to reach the lane: every stretch lies to one side of it (`_spot`).
static func _stretches(side: Dictionary, lots: Array, towers: Array, door: Vector2) -> Array:
	var span: Vector2 = side["span"]
	var margin := WorldGenCurbConfig.margin
	var cut := (
		maxf(WorldGenDistrictConfig.crossing_reach, WorldGenDistrictConfig.sidewalk) + margin
	)
	var near := DistrictCurbs.lane_rect(side, span.x, span.x + span.y).grow(margin)
	var blocked: Array = DistrictCurbs.mouths(lots, side) + [door]
	for tower: Dictionary in towers:
		for strip: Rect2 in tower["strips"]:
			if strip.intersects(near):
				blocked.append(DistrictCurbs.range_of(side, strip))
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var hi := span.x + span.y - cut
	var at := span.x + cut
	var out: Array = []
	for range_: Vector2 in blocked + [Vector2(hi + margin, hi + margin)]:
		if minf(range_.x - margin, hi) - at >= WorldGenCurbConfig.loading_length:
			out.append(Vector2(at, minf(range_.x - margin, hi)))
		at = maxf(at, range_.y + margin)
	return out


## The strip straight out of the front door of the tower of `block` (`HouseSpawner.door_zones`), in
## the layout's frame.
static func _front_strip(block: Dictionary) -> Rect2:
	var zones := HouseSpawner.door_zones(block["plan"], block["tower_seed"], block["turn"])
	var door: Vector2 = block["front"]
	var front: Dictionary = zones.filter(
		func(zone: Dictionary) -> bool: return (zone["pos"] as Vector2).is_equal_approx(door),
	)[0]
	return DistrictLayout.shifted(front["strip"], block["corner"])


## Where along the curb of `side` its zone starts, in the free `stretches` of it round the front
## door strip at `door` (`Vector2(from, to)` along the curb): as near the strip as one fits, on the
## side the lane's traffic reaches after passing the door, else on the other; null when neither side
## has the room.
static func _spot(side: Dictionary, door: Vector2, stretches: Array) -> Variant:
	var after: Variant = null
	var before: Variant = null
	for stretch: Vector2 in stretches:
		if stretch.x >= door.y and after == null:
			after = stretch.x
		elif stretch.y <= door.x:
			before = stretch.y - WorldGenCurbConfig.loading_length
	var way: Vector2 = DistrictCurbs.TRAFFIC[side["toward"]]
	var forward := way.x + way.y > 0.0
	var past: Variant = after if forward else before
	if past != null:
		return past
	return before if forward else after


## The record of the zone from `from` to `to` along `side`.
static func _zone(side: Dictionary, from: float, to: float) -> Dictionary:
	var rect := DistrictCurbs.lane_rect(side, from, to)
	return {
		"rect": rect,
		"center": rect.get_center(),
		"facing": DistrictCurbs.TRAFFIC[side["toward"]],
		"angle": DistrictLots.STRAIGHT,
		"corners": DistrictCurbs.corners_of(rect, side["toward"]),
		"variant": KIND,
		"kind": KIND,
		"block": side["block"],
		"road": DistrictCurbs.road_index(side["k"], side["horizontal"]),
	}
