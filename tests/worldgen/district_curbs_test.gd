extends GameTest
## Curbside parking on a district's roads (#297): each of the eight roads draws one of four options
## from a stream of its own (none, a parking lane on one side, lanes on both, a kerb extension on
## one side); a road with parking is built wider, its driving lanes alone one road tile and each
## parked side a floor beside it. The seed reproduces every choice and shifts no other draw; a
## sweep of seeds draws all four; an outer road never draws both, parks only on its block's side
## and has its sidewalk where the lane is; a parked road's driving width fits a van with margin to
## spare; its dash, glyph and lane width are the driving lanes'; its zebra runs over the lane or
## extension too and its landing grows from the outer edge; a lot driveway's mouth is plain asphalt
## across; with `worldgen.curbs` off a district has none of it. Read through `DistrictCurbs`,
## `DistrictLayout.compute` and a built district's street floors (`DistrictReads`).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Digest := preload("res://tests/_worldgen/layout_digest.gd")
const StreetMarks := preload("res://scenes/objects/decals/street_marks.gd")
## The seeds whose choices are swept, and the ones whose layouts and floors are checked.
const SWEEP := 40
const LAYOUTS := [1, 2, 3, 4, 5, 8, 11, 16, 33]
const BUILT := [3, 5]
## How many options a choice parks, by option.
const SIDES := { "none": 0, "one": 1, "both": 2, "cut_in": 1 }
## The side of an outer road its block lies on: `[axis, k]` -> unit vector from the road.
const BLOCK_SIDE := {
	["across", 0]: Vector2.RIGHT,
	["across", 3]: Vector2.LEFT,
	["down", 0]: Vector2.DOWN,
	["down", 3]: Vector2.UP,
}
## The digest (`layout_digest.gd`) of each seed's whole layout as it was built before this ticket
## (recorded from `cd74b57f`, the commit before it): with curbs off every one is built again.
const BEFORE := {
	1: 3_890_819_634,
	2: 206_799_787,
	3: 2_646_498_536,
	4: 3_601_233_116,
	5: 1_462_843_407,
	7: 3_777_084_788,
	8: 2_362_579_589,
	11: 1_319_931_308,
	16: 3_835_792_730,
	33: 1_783_100_019,
}
## The longest a parked side's floor is (px): it is one lane wide, so a block's side is one floor.
const LANE_TILE_MAX := 720.0
## The junctions of a district: four roads each way cross in sixteen, each one floor however wide
## its roads were built (the widest, 590 across, is under the longest a floor may be here).
const JUNCTIONS := 16
## A lane dash lies this near (px) its road tile's middle line.
const MIDDLE := 6.0


func describe() -> Dictionary:
	return {
		"name": "Roads draw curbside parking and are built wider for it",
		"description": "Per-road choice reproduced by the seed, all four options in a sweep, outer "
			+ "roads never both; built widths, the lane beside the road tile, marks in the driving "
			+ "lanes, crossings and landings over the lane, plain asphalt across a driveway.",
		"tags": ["worldgen", "district", "street", "parking", "curb"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	# Registered so the switch is restored however the test ends.
	s.set_static(WorldGenCurbConfig, &"enabled", true)


func run(t: TestContext) -> void:
	_check_choices(t)
	for district_seed: int in LAYOUTS:
		var layout := DistrictLayout.compute(district_seed, "")
		var off := _without_curbs(district_seed)
		_check_widths(t, district_seed, layout, off)
		_check_floors(t, district_seed, layout)
		_check_landings(t, district_seed, layout)
		_check_same_draws(t, district_seed, layout, off)
	_check_off(t)
	_check_mouths(t)
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_marks(t, "seed %d" % district_seed, district)
		district.queue_free()
		await t.frames(2)


## The layout of `district_seed` with curbside parking off.
func _without_curbs(district_seed: int) -> Dictionary:
	WorldGenCurbConfig.enabled = false
	var layout := DistrictLayout.compute(district_seed, "")
	WorldGenCurbConfig.enabled = true
	return layout


## The seed reproduces each road's choice; a sweep of seeds draws every option on an inner road and
## an outer road never draws both, parks on its block's side only.
func _check_choices(t: TestContext) -> void:
	var seen := { "inner": {}, "outer": {} }
	for district_seed in range(1, SWEEP + 1):
		var picks := DistrictCurbs.choose_all(district_seed)
		t.check(
			picks == DistrictCurbs.choose_all(district_seed),
			"seed %d: the choices differ between two draws" % district_seed,
		)
		for axis: String in ["across", "down"]:
			_check_axis(t, "seed %d, %s" % [district_seed, axis], picks[axis], axis, seen)
	for option: String in Curbs.OPTIONS:
		t.check(seen["inner"].has(option), "no inner road drew %s in %d seeds" % [option, SWEEP])
		t.check(
			seen["outer"].has(option) or option == "both",
			"no outer road drew %s in %d seeds" % [option, SWEEP],
		)


## The four choices `picks` of the roads of `axis`; their options are noted in `seen`.
func _check_axis(
	t: TestContext,
	label: String,
	picks: Array,
	axis: String,
	seen: Dictionary,
) -> void:
	t.check(picks.size() == 4, "%s has %d roads" % [label, picks.size()])
	for k in picks.size():
		var outer := k == 0 or k == 3
		var at := "%s road %d" % [label, k]
		seen["outer" if outer else "inner"][picks[k]["option"]] = true
		_check_choice(t, at, picks[k], k)
		if outer:
			_check_block_side(t, at, picks[k], BLOCK_SIDE[[axis, k]])


## A road's choice parks the number of sides its option says, and an outer road (the first and last)
## never draws both.
func _check_choice(t: TestContext, at: String, pick: Dictionary, k: int) -> void:
	var sides: Array = pick["sides"]
	t.check(sides.size() == SIDES.get(pick["option"], -1), "%s parks %d sides" % [at, sides.size()])
	t.check(
		not (pick["option"] == "both" and (k == 0 or k == 3)),
		"%s: an outer road draws both" % at,
	)


## An outer road parks on its block's side `block_side` only.
func _check_block_side(t: TestContext, at: String, pick: Dictionary, block_side: Vector2) -> void:
	var sides: Array = pick["sides"]
	t.check(
		sides.is_empty() or sides == [block_side],
		"%s parks on %s, not its block's side" % [at, sides],
	)


## The layout reports each road's built width: its config width without parking, else the driving
## width and a lane per parked side; the district grows by exactly what the roads grew.
func _check_widths(t: TestContext, district_seed: int, layout: Dictionary, off: Dictionary) -> void:
	var growth := { "across": 0.0, "down": 0.0 }
	for axis: String in ["across", "down"]:
		for k in 4:
			var pick: Dictionary = layout["curbs"][axis][k]
			var want := Curbs.PLAIN
			if not (pick["sides"] as Array).is_empty():
				want = Curbs.DRIVING + Curbs.LANE * (pick["sides"] as Array).size()
			var width: float = layout["roads"][axis][k]
			t.expect_near(width, want, 0.01, "seed %d: %s road %d's width" % [
				district_seed, axis, k,
			])
			growth[axis] += want - Curbs.PLAIN
			t.check(
				pick == DistrictCurbs.choose_all(district_seed)[axis][k],
				"seed %d: the layout's choice of %s road %d is not the seed's" % [
					district_seed, axis, k,
				],
			)
			t.check(
				off["roads"][axis][k] == Curbs.PLAIN,
				"seed %d: curbs off, %s road %d is %s" % [
					district_seed, axis, k, off["roads"][axis][k],
				],
			)
	var grown: Vector2 = (layout["extent"] as Rect2).size - (off["extent"] as Rect2).size
	t.expect_near(
		grown.x,
		growth["across"],
		0.01,
		"seed %d: the district's growth across" % district_seed,
	)
	t.expect_near(
		grown.y,
		growth["down"],
		0.01,
		"seed %d: the district's growth down" % district_seed,
	)


## Every parked side is a floor of its own against a road tile of the driving width, with the
## block's sidewalk past it; the floors never overlap; no road tile is cut across.
func _check_floors(t: TestContext, district_seed: int, layout: Dictionary) -> void:
	var streets: Array = layout["streets"]
	var label := "seed %d" % district_seed
	var pair := Curbs.overlap(streets)
	t.check(pair.is_empty(), "%s: floors overlap: %s" % [label, pair])
	var roads := Curbs.of_role(streets, "road")
	var parked := Curbs.of_role(streets, "curb_lane") + Curbs.of_role(streets, "kerb")
	for road: Dictionary in roads:
		var rect: Rect2 = road["rect"]
		var width := Curbs.across(rect, road["along_x"])
		t.check(
			is_equal_approx(width, Curbs.PLAIN) or is_equal_approx(width, Curbs.DRIVING),
			"%s: a road tile is %s across" % [label, width],
		)
	for tile: Dictionary in parked:
		_check_parked(t, label, tile, roads, streets)
	_check_lane_cuts(t, label, parked)
	var junctions := Curbs.of_role(streets, "junction")
	t.check(
		junctions.size() == JUNCTIONS,
		"%s: %d junction floors, one each is %d" % [label, junctions.size(), JUNCTIONS],
	)


## No parked-side floor is longer than `LANE_TILE_MAX`, and no two of one side and role lie end to
## end unless together they are (a block's side that fits one floor is one).
func _check_lane_cuts(t: TestContext, label: String, parked: Array) -> void:
	for a: Dictionary in parked:
		var length := Curbs.across(a["rect"], not a["along_x"])
		t.check(
			length <= LANE_TILE_MAX + 0.5,
			"%s: a %s floor %s long" % [label, a["role"], length],
		)
		for b: Dictionary in parked:
			if a["role"] != b["role"] or a["along_x"] != b["along_x"] or a == b:
				continue
			if Curbs.beside(a["rect"], b["rect"], a["along_x"]) != Vector2.ZERO:
				continue
			var joined := (a["rect"] as Rect2).merge(b["rect"])
			var ends := Curbs.across(joined, not a["along_x"])
			var whole := Curbs.across(joined, a["along_x"]) <= Curbs.LANE + 0.5
			if whole and is_equal_approx(ends, length + Curbs.across(b["rect"], not a["along_x"])):
				t.check(
					ends > LANE_TILE_MAX,
					"%s: two %s floors end to end make %s, one would do" % [label, a["role"], ends],
				)


## The parked-side floor `tile`: its road tile, its width, the sidewalk past it and its curbs.
func _check_parked(
	t: TestContext,
	label: String,
	tile: Dictionary,
	roads: Array,
	streets: Array,
) -> void:
	var rect: Rect2 = tile["rect"]
	var along_x: bool = tile["along_x"]
	var kerb: bool = tile["role"] == "kerb"
	var at := "%s: the %s at %s" % [label, tile["role"], rect.position]
	t.check(is_equal_approx(Curbs.across(rect, along_x), Curbs.LANE), "%s is %s" % [at, rect.size])
	t.check(
		tile["kind"] == ("sidewalk" if kerb else "street") and tile["block"] == -1,
		"%s is a %s of block %d" % [at, tile["kind"], tile["block"]],
	)
	var road := _road_of(tile, roads)
	if not t.require(not road.is_empty(), "%s lies against no road tile" % at):
		return
	var toward := Curbs.beside(rect, road["rect"], along_x)
	var driving := Curbs.across(road["rect"], along_x)
	t.check(
		driving >= 2.0 * (Curbs.VAN + Curbs.MARGIN),
		"%s: its road is %s across" % [at, driving],
	)
	t.check(is_equal_approx(driving, Curbs.DRIVING), "%s: its road is not the driving width" % at)
	_check_past(t, at, tile, toward, streets)
	_check_curbs(t, at, [tile, road], toward, kerb or _has_kerb(road, toward, streets))


## The road tile of `roads` the parked-side floor `tile` lies against ({} for none).
func _road_of(tile: Dictionary, roads: Array) -> Dictionary:
	for candidate: Dictionary in roads:
		if candidate["along_x"] != tile["along_x"]:
			continue
		if Curbs.beside(tile["rect"], candidate["rect"], tile["along_x"]) != Vector2.ZERO:
			return candidate
	return {}


## The block's sidewalk lies just past the outer edge of the parked side `tile`, `toward` away from
## its road.
func _check_past(
	t: TestContext,
	at: String,
	tile: Dictionary,
	toward: Vector2,
	streets: Array,
) -> void:
	var past := (tile["rect"] as Rect2).get_center() + toward * (Curbs.LANE * 0.5 + 2.0)
	var walks := Curbs.at(streets, past).filter(
		func(s: Dictionary) -> bool: return s["kind"] == "sidewalk" and s["block"] >= 0,
	)
	t.check(walks.size() == 1, "%s has no block's sidewalk past its outer edge" % at)


## Whether the road tile `road` has a kerb extension of `streets` along its side `toward`.
func _has_kerb(road: Dictionary, toward: Vector2, streets: Array) -> bool:
	return Curbs.of_role(streets, "kerb").any(
		func(k: Dictionary) -> bool:
			return Curbs.beside(k["rect"], road["rect"], road["along_x"]) == toward,
	)


## A kerb extension has a curb on its road side and its road a gutter along it; a lane has a gutter
## on its sidewalk side and its road none along it (but where it is plain asphalt across a driveway
## in a kerb extension, `kerbed`). `pair` is `[the parked side, its road tile]`, `toward` the way
## from the road to the side.
func _check_curbs(
	t: TestContext,
	at: String,
	pair: Array,
	toward: Vector2,
	kerbed: bool,
) -> void:
	var edges: Array = pair[0]["edges"]
	var gutter: Array = pair[1]["edges"]
	if pair[0]["role"] == "kerb":
		t.check(edges.has(-toward), "%s has no curb on the road side" % at)
	else:
		t.check(edges.has(toward), "%s has no gutter on the sidewalk side" % at)
	t.check(gutter.has(toward) == kerbed, "%s: the road tile's gutter by it is %s" % [at, gutter])


## Every crossing of a road tile or parked side has a landing: its strip and the sidewalk's depth
## on both sides of it, so over a parked road the landing grows from the lane's outer edge.
func _check_landings(t: TestContext, district_seed: int, layout: Dictionary) -> void:
	var counted := 0
	for tile: Dictionary in layout["streets"]:
		for crossing: Dictionary in tile["crossings"]:
			counted += 1
			_check_landing(t, "seed %d" % district_seed, tile, crossing["side"], layout["landings"])
	t.check(counted > 0, "seed %d has no crossings" % district_seed)


## The crossing at `side` of `tile` has its landing among `landings`, `REACH` deep.
func _check_landing(
	t: TestContext,
	label: String,
	tile: Dictionary,
	side: Vector2,
	landings: Array,
) -> void:
	var strip := _strip(tile["rect"], side)
	var grow := Curbs.SIDEWALK
	var want := strip.grow_individual(
		grow if side.x == 0.0 else 0.0,
		grow if side.x != 0.0 else 0.0,
		grow if side.x == 0.0 else 0.0,
		grow if side.x != 0.0 else 0.0,
	)
	t.check(
		landings.any(func(l: Rect2) -> bool: return l.is_equal_approx(want)),
		"%s: no landing %s for the crossing of the %s at %s" % [
			label, want, tile["role"], (tile["rect"] as Rect2).position,
		],
	)
	var deep := strip.size.y if side.x == 0.0 else strip.size.x
	t.check(is_equal_approx(deep, Curbs.REACH), "%s: a crossing is %s" % [label, strip.size])


## The strip `REACH` deep along the end of `rect` at `side`.
func _strip(rect: Rect2, side: Vector2) -> Rect2:
	match side:
		Vector2.UP:
			return Rect2(rect.position, Vector2(rect.size.x, Curbs.REACH))
		Vector2.DOWN:
			return Rect2(rect.position.x, rect.end.y - Curbs.REACH, rect.size.x, Curbs.REACH)
		Vector2.LEFT:
			return Rect2(rect.position, Vector2(Curbs.REACH, rect.size.y))
	return Rect2(rect.end.x - Curbs.REACH, rect.position.y, Curbs.REACH, rect.size.y)


## The choices shift no other draw: each block's plan, turn, build seed and lot are as with curbs
## off.
func _check_same_draws(
	t: TestContext,
	district_seed: int,
	layout: Dictionary,
	off: Dictionary,
) -> void:
	for block in 9:
		for key: String in ["plan", "turn", "tower_seed", "size"]:
			t.check(
				layout["blocks"][block][key] == off["blocks"][block][key],
				"seed %d: block %d's %s changed with the curbs" % [district_seed, block, key],
			)
		t.check(
			layout["blocks"][block].has("lot") == off["blocks"][block].has("lot"),
			"seed %d: block %d's lot changed with the curbs" % [district_seed, block],
		)


## With the switch off no road is parked or widened and no floor is a lane or extension, and the
## whole layout (every floor's rect, edges, marks and mark key, the lots, landings, shells) is the
## one built before this ticket.
func _check_off(t: TestContext) -> void:
	for district_seed: int in BEFORE:
		t.check(
			Digest.of(_without_curbs(district_seed)) == BEFORE[district_seed],
			"seed %d: curbs off, the layout is not the one built before" % district_seed,
		)
	for district_seed in [1, 2, 3, 5]:
		var layout := _without_curbs(district_seed)
		for axis: String in ["across", "down"]:
			t.check(
				layout["roads"][axis] == [200.0, 200.0, 200.0, 200.0],
				"seed %d: curbs off, %s roads are %s" % [
					district_seed,
					axis,
					layout["roads"][axis],
				],
			)
		var parked := (layout["streets"] as Array).filter(
			func(s: Dictionary) -> bool: return s["role"] in ["curb_lane", "kerb"],
		)
		t.check(
			parked.is_empty(),
			"seed %d: curbs off, %d parked floors" % [district_seed, parked.size()],
		)


## Where a lot's driveway meets a parked side, the floor across the driveway's mouth is plain
## asphalt: never a kerb extension.
func _check_mouths(t: TestContext) -> void:
	var probed := 0
	for district_seed in range(1, SWEEP + 1):
		var layout := DistrictLayout.compute(district_seed, "")
		for lot: Dictionary in layout["lots"]:
			probed += _check_mouth(t, district_seed, lot, layout["streets"])
	t.check(probed > 0, "premise: some lot's driveway meets a parked side in %d seeds" % SWEEP)


## How many parked floors lie across the mouth of `lot`, each checked to be asphalt.
func _check_mouth(t: TestContext, district_seed: int, lot: Dictionary, streets: Array) -> int:
	var street: Vector2 = lot["street"]
	var reach := Curbs.SIDEWALK * 0.5 + Curbs.LANE * 0.5 + 2.0
	var past := (lot["mouth"] as Rect2).get_center() + street * reach
	var floors := Curbs.at(streets, past).filter(
		func(s: Dictionary) -> bool: return s["role"] in ["kerb", "curb_lane"],
	)
	for piece: Dictionary in floors:
		t.check(
			piece["role"] == "curb_lane",
			"seed %d: a kerb extension across the mouth of the lot of block %d" % [
				district_seed, lot["block"],
			],
		)
	return floors.size()


## The marks of a built district: a parked road's dash and lane glyphs are in its driving lanes
## (the tile's own halves), a parked side has no dash or glyph but its crossing over its width, and
## every crossing and glyph laid is a size the pre-warm paints.
func _check_marks(t: TestContext, label: String, district: Node2D) -> void:
	var tally := { "dashes": 0, "crossings": 0, "kerb": 0, "cold": {} }
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer == null or not piece["role"] in ["road", "curb_lane", "kerb"]:
			continue
		var at := "%s: the %s at %s" % [label, piece["role"], piece["node"].position]
		if piece["role"] == "kerb":
			tally["kerb"] += _check_lane(t, at, piece["node"], layer)
		elif piece["role"] == "curb_lane":
			tally["crossings"] += _check_lane(t, at, piece["node"], layer)
		elif Curbs.across_size(
			piece["node"].size,
			piece["node"].marks["along_x"],
		) > Curbs.PLAIN + 1.0:
			tally["dashes"] += _check_driving(t, at, piece["node"], layer)
		_note_cold(piece["node"], layer, tally["cold"])
	t.check(tally["dashes"] > 0, "%s: no lane dashes on a parked road" % label)
	t.check(tally["crossings"] > 0, "%s: no crossing over a parking lane" % label)
	t.check(tally["kerb"] > 0, "%s: no zebra over a kerb extension" % label)
	t.check(tally["cold"].is_empty(), "%s: painted cold: %s" % [label, tally["cold"].keys()])


## The parking-lane or kerb-extension floor `node` (marks `layer`) has no centre line or glyph and
## every crossing the lane's width by the reach, painted (a kerb extension's zebra too, kerb to
## kerb); how many crossings. A floor with a crossing entry has as many painted.
func _check_lane(t: TestContext, at: String, node: Node2D, layer: Node) -> int:
	var along_x: bool = node.marks["along_x"]
	t.check(layer.laid("glyph").is_empty(), "%s has a lane glyph" % at)
	t.check(not node.marks["lane"], "%s has a centre line" % at)
	for mark: Rect2 in layer.laid("crossing"):
		t.check(
			is_equal_approx(Curbs.across(mark, along_x), Curbs.LANE)
				and is_equal_approx(Curbs.across(mark, not along_x), Curbs.REACH),
			"%s: its crossing is %s" % [at, mark.size],
		)
	var entries: Array = node.marks["crossings"]
	t.expect_eq(layer.laid("crossing").size(), entries.size(), "%s: its zebras laid" % at)
	return entries.size()


## Every crossing and glyph laid on `node` (marks `layer`) that the pre-warm does not paint is
## noted in `cold`.
func _note_cold(node: Node2D, layer: Node, cold: Dictionary) -> void:
	var warmed := _warmed()
	for kind: String in warmed:
		for mark: Rect2 in layer.laid(kind):
			var size := mark.size
			if node.marks["along_x"]:
				size = Vector2(mark.size.y, mark.size.x)
			if not warmed[kind].any(func(w: Vector2) -> bool: return w.is_equal_approx(size)):
				cold["%s %s" % [kind, size]] = true


## The dashes and glyphs of the parked road's tile `node` (marks `layer`) lie in its driving lanes:
## the dash down the tile's middle, each glyph in one half of it, one lane wide less the margin.
func _check_driving(t: TestContext, at: String, node: Node2D, layer: Node) -> int:
	var along_x: bool = node.marks["along_x"]
	var width := Curbs.across_size(node.size, along_x)
	var dashes: Array = layer.decals().filter(
		func(mark: Array) -> bool: return mark[2] == &"dash",
	)
	for mark: Array in dashes:
		var centre := (mark[1] as Rect2).get_center()
		t.check(
			absf((centre.y if along_x else centre.x) - width * 0.5) <= MIDDLE,
			"%s: its dash %s is off the driving lanes' middle" % [at, mark[1]],
		)
	for glyph: Rect2 in layer.laid("glyph"):
		var from := glyph.position.y if along_x else glyph.position.x
		var size := Curbs.across(glyph, along_x)
		t.check(
			(from >= -0.5 and from + size <= width * 0.5 + 0.5)
				or (from >= width * 0.5 - 0.5 and from + size <= width + 0.5),
			"%s: its glyph %s is not in one driving lane" % [at, glyph],
		)
		t.expect_near(size, width * 0.5 - 20.0, 0.5, "%s: its glyph's width" % at)
	return dashes.size()


## The sizes `DistrictPrewarm` warms for the crossing and glyph painters, across by along.
func _warmed() -> Dictionary:
	var warmed := { "crossing": [], "glyph": [] }
	var painters := { "crossing_painter.gd": "crossing", "road_glyph_painter.gd": "glyph" }
	for request: Dictionary in DistrictPrewarm.street_requests():
		var file := (request["painter"] as Script).resource_path.get_file()
		if painters.has(file):
			warmed[painters[file]].append(request["size"])
	return warmed
