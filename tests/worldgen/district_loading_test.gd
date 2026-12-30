extends GameTest
## Loading zones (#298): every block of a district without a parking lot has exactly one loading
## zone, a stretch at the curb on the street its tower's front door faces. Read through
## `DistrictLayout.compute` (many seeds) and built districts (`DistrictReads.get_bays`, after the
## curb bays; `WorldGen.get_streetlights` / `get_clutter`: none stands in a zone or its door band).
## The zone is past its front door the way the lane's traffic drives, clear of the door strips,
## crossings, landings, lot mouths and curb bays. Where that side of the road parks nothing the side
## alone becomes a cut-in (a kerb extension the zone is notched into); no road's draw changes. A
## block without room beside its door grows along that street. The seed reproduces its zones and
## shifts no other draw; with `worldgen.loading` off a district's curbs are as before there were
## zones.
## Re-pinned for #343: every road drives 340 px wide (was 200 without parking, 300 with it), so the
## digests are re-recorded (at the old widths all ten old ones still match).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const Digest := preload("res://tests/_worldgen/layout_digest.gd")
## The seeds whose layouts are swept, and the ones built.
const SWEEP := 40
const BUILT := [4, 8, 19]
## The seeds whose floors are measured, and the thinnest a sidewalk floor may be (px): the cuts
## along a strip of sidewalk behind notches lie at least 20 px from each other and from its ends
## (two holes keep `MARGIN` apart; a zone comes 100 px along a strip that starts at most 80 px
## along, a lot's bay 118 px along one that starts at most 96), and a lot less than 16 px past a
## strip is reached by it.
const FLOOR_SWEEP := 150
const THINNEST := 16.0
## A door strip reach (px) too short to cross the sidewalk to the lane.
const SHORT_REACH := 50.0
## A car's kerb-side door reaches 54.06 px out; the door band over the sidewalk is a little more.
const DOOR_BAND := 55.0
## A loading zone's length along the curb and depth across it (px): `loading_length` by the lane.
const LENGTH := 320.0
## A zone keeps this far (px) off every door strip, crossing, landing and lot mouth.
const MARGIN := 20.0
## `_curbs_of` each seed's layout as a district with curbside parking and no loading zones in its
## code builds it (recorded from `e331631a`, before #298, and again for #343 with 340 px roads):
## with loading off every one is built again.
const BEFORE := {
	1: 3_932_591_251,
	2: 1_111_790_755,
	3: 3_191_516_877,
	4: 3_537_413_930,
	5: 1_828_028_146,
	7: 35_641_125,
	8: 882_777_444,
	11: 1_420_063_342,
	16: 4_283_467_957,
	33: 3_374_355_221,
}

## What the sweep has seen, for its premises.
var _seen := {}


func describe() -> Dictionary:
	return {
		"name": "Every block without a lot has a loading zone at its front door's curb",
		"description": "Over a sweep of seeds each block has a parking lot or exactly one loading "
			+ "zone, on its front street, clear of door strips, crossings, landings and mouths.",
		"tags": ["worldgen", "district", "street", "parking", "loading"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	# Registered so the switches are restored however the test ends.
	s.set_static(WorldGenCurbConfig, &"enabled", true)
	s.switch(&"worldgen.loading", true)
	# The loading-off layout is compared with the one recorded before checkpoints: a closed ring.
	s.switch(&"worldgen.checkpoints", false)
	s.set_static(
		WorldGenStreetConfig,
		&"streetlight_door_strip_reach",
		WorldGenStreetConfig.streetlight_door_strip_reach,
	)


func run(t: TestContext) -> void:
	for district_seed in range(1, SWEEP + 1):
		var layout := DistrictLayout.compute(district_seed, "")
		_check_layout(t, district_seed, layout)
		_check_sides(t, district_seed, layout)
		_check_draws(t, district_seed, layout)
	for want: String in ["forced a road with no parking", "forced the other side of a lane",
			"forced the other side of a cut-in", "on a lane drawn", "on a cut-in drawn",
			"past its door", "before its door", "in the junction approach", "by a grown block"]:
		t.check(_seen.has(want), "premise: no seed of the sweep has a zone %s" % want)
	_check_off(t)
	_check_floors(t)
	_check_short_strips(t)
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_built(t, district_seed, district)
		district.queue_free()
		await t.frames(2)


## Each block of `layout` has a lot or exactly one zone, and each zone is where it must be.
func _check_layout(t: TestContext, district_seed: int, layout: Dictionary) -> void:
	var zones: Array = layout.get("zones", [])
	for block: Dictionary in layout["blocks"]:
		var mine := zones.filter(
			func(zone: Dictionary) -> bool: return zone["block"] == block["block"],
		)
		var label := "seed %d, block %d" % [district_seed, block["block"]]
		var want := 0 if block.has("lot") else 1
		if not t.require(mine.size() == want, "%s has %d loading zones" % [label, mine.size()]):
			continue
		if want == 1:
			_check_front(t, label, block, mine[0], layout)
			_check_clear(t, label, mine[0], layout)
			_check_door(t, label, block, mine[0], layout)


## The zone `zone` lies in the lane just past the pavement on the side the block's front faces,
## along the curb the way that lane's traffic drives, on parking asphalt.
func _check_front(
	t: TestContext,
	label: String,
	block: Dictionary,
	zone: Dictionary,
	layout: Dictionary,
) -> void:
	var out: Vector2 = block["outward"]
	var rect: Rect2 = zone["rect"]
	var lane := _front_lane(block)
	t.check(lane.grow(0.01).encloses(rect), "%s: the zone %s is not in %s" % [label, rect, lane])
	var along_x := out.y != 0.0
	t.expect_near(Curbs.across(rect, not along_x), LENGTH, 0.01, "%s: the zone's length" % label)
	t.expect_near(Curbs.across(rect, along_x), Curbs.LANE, 0.01, "%s: the zone's depth" % label)
	t.check(Curbs.kerb_of(zone).is_equal_approx(-out), "%s: facing %s" % [label, zone["facing"]])
	var along := Vector2.RIGHT if along_x else Vector2.DOWN
	for step: float in [-0.49, -0.25, 0.0, 0.25, 0.49]:
		var floors := Curbs.at(layout["streets"], rect.get_center() + along * LENGTH * step)
		t.check(
			floors.size() == 1 and floors[0]["role"] == "curb_lane",
			"%s: the zone is not on parking asphalt at %s" % [label, step],
		)


## The lane beside the pavement of `block` on the side its front faces.
func _front_lane(block: Dictionary) -> Rect2:
	var pavement: Rect2 = (block["area"] as Rect2).grow(Curbs.SIDEWALK)
	match block["outward"]:
		Vector2.DOWN:
			return Rect2(pavement.position.x, pavement.end.y, pavement.size.x, Curbs.LANE)
		Vector2.UP:
			return Rect2(pavement.position.x, pavement.position.y - Curbs.LANE, pavement.size.x,
					Curbs.LANE)
		Vector2.RIGHT:
			return Rect2(pavement.end.x, pavement.position.y, Curbs.LANE, pavement.size.y)
	return Rect2(pavement.position.x - Curbs.LANE, pavement.position.y, Curbs.LANE,
			pavement.size.y)


## The zone keeps `MARGIN` off every tower's door strip, every landing (so every crossing) and
## every lot's mouth, and every curb bay keeps as far off it.
func _check_clear(t: TestContext, label: String, zone: Dictionary, layout: Dictionary) -> void:
	var near := (zone["rect"] as Rect2).grow(MARGIN - 0.01)
	for bay: Dictionary in layout["bays"]:
		t.check(
			not near.intersects(bay["rect"]),
			"%s: the zone %s has the curb bay %s by it" % [label, zone["rect"], bay["rect"]],
		)
	for block: Dictionary in layout["blocks"]:
		for strip: Rect2 in _strips(block):
			t.check(
				not near.intersects(strip),
				"%s: the zone %s is by block %d's door strip %s" % [
					label, zone["rect"], block["block"], strip,
				],
			)
	for landing: Rect2 in layout["landings"]:
		t.check(
			not near.intersects(landing),
			"%s: the zone %s is by the landing %s" % [label, zone["rect"], landing],
		)
	for lot: Dictionary in layout["lots"]:
		t.check(
			not near.intersects(_mouth_over(lot)),
			"%s: the zone is by the mouth of block %d's lot" % [label, lot["block"]],
		)


## The door strips (front and exits) of the tower of `block`, in the layout's frame.
func _strips(block: Dictionary) -> Array:
	return HouseSpawner.door_zones(block["plan"], block["tower_seed"], block["turn"]).map(
		func(zone: Dictionary) -> Rect2:
			var strip: Rect2 = zone["strip"]
			return Rect2(strip.position + block["corner"], strip.size),
	)


## The mouth of `lot` stretched over the sidewalk and the lane past it.
func _mouth_over(lot: Dictionary) -> Rect2:
	var mouth: Rect2 = lot["mouth"]
	var past: Vector2 = (lot["street"] as Vector2) * (Curbs.SIDEWALK + Curbs.LANE)
	return mouth.merge(Rect2(mouth.position + past, mouth.size))


## The zone is beside the strip of its front door, on the side a van reaches after passing the door
## (`facing`, the way traffic drives), before it only when no zone fits past it; and no zone fits
## between the strip and it. What was seen is noted in `seen`.
func _check_door(
	t: TestContext,
	label: String,
	block: Dictionary,
	zone: Dictionary,
	layout: Dictionary,
) -> void:
	var door: Vector2 = (block["corner"] as Vector2) + block["front"]
	var strips := _strips(block).filter(
		func(strip: Rect2) -> bool: return strip.grow(0.5).has_point(door),
	)
	if not t.require(strips.size() == 1, "%s: %d front door strips" % [label, strips.size()]):
		return
	var facing: Vector2 = zone["facing"]
	if _in_approach(block, zone["rect"]):
		_seen["in the junction approach"] = true
	var past := _reach(zone["rect"], facing) > _reach(strips[0], facing)
	_seen["past its door" if past else "before its door"] = true
	if not past:
		var fit := _nearest_fit(block, strips[0], facing, layout)
		t.check(fit == INF, "%s: before its door, though one fits %.0f px past it" % [label, fit])
	var way := facing if past else -facing
	var gap := _gap(strips[0], zone["rect"], way)
	var nearest := _nearest_fit(block, strips[0], way, layout)
	t.check(gap >= 0.0, "%s: the zone and its front door strip overlap along the curb" % label)
	t.check(nearest >= gap - 2.0, "%s: %.0f px from its door strip, one fits at %.0f" % [
		label, gap, nearest,
	])


## Whether `rect` reaches into the junction approach of the front lane of `block`: nearer an end of
## it than a curb bay may come (the crossing's 58 px and the approach's 60).
func _in_approach(block: Dictionary, rect: Rect2) -> bool:
	var lane := _front_lane(block)
	var along := 0 if (block["outward"] as Vector2).y != 0.0 else 1
	return (
		rect.position[along] - lane.position[along] < 117.5
		or lane.end[along] - rect.end[along] < 117.5
	)


## How far along `way` the middle of `rect` lies.
func _reach(rect: Rect2, way: Vector2) -> float:
	return rect.get_center().dot(way)


## The room between `strip` and `rect` along `way` (from the strip toward the rect).
func _gap(strip: Rect2, rect: Rect2, way: Vector2) -> float:
	var half := way.abs()
	return _reach(rect, way) - _reach(strip, way) - (rect.size + strip.size).dot(half) * 0.5


## The least gap from `strip` along `way` at which a zone would fit in the front lane of `block`
## clear of everything (tried every px), INF when none would.
func _nearest_fit(block: Dictionary, strip: Rect2, way: Vector2, layout: Dictionary) -> float:
	var lane := _front_lane(block)
	var along_x := way.x != 0.0
	var size := Vector2(LENGTH, Curbs.LANE) if along_x else Vector2(Curbs.LANE, LENGTH)
	var gap := 0.0
	while gap < lane.size.dot(way.abs()):
		var from := _reach(strip, way) + strip.size.dot(way.abs()) * 0.5 + gap
		var middle := lane.get_center()
		if along_x:
			middle.x = (from + LENGTH * 0.5) * way.x
		else:
			middle.y = (from + LENGTH * 0.5) * way.y
		var rect := Rect2(middle - size * 0.5, size)
		if lane.grow(0.01).encloses(rect) and _free(rect, layout):
			return gap
		gap += 1.0
	return INF


## Whether a zone on `rect` would keep `MARGIN` off every door strip, landing and lot mouth.
func _free(rect: Rect2, layout: Dictionary) -> bool:
	var near := rect.grow(MARGIN - 0.01)
	var blocked: Array = layout["landings"].duplicate()
	for block: Dictionary in layout["blocks"]:
		blocked.append_array(_strips(block))
	for lot: Dictionary in layout["lots"]:
		blocked.append(_mouth_over(lot))
	return not blocked.any(func(other: Rect2) -> bool: return near.intersects(other))


## Each road is built as it drew it, but that the front side of every block without a lot is parked:
## a side parked for a zone alone is a kerb extension the zone is notched into, a side drawn keeps
## its kind, and each road is as wide as the sides it parks. What was seen is noted.
func _check_sides(t: TestContext, district_seed: int, layout: Dictionary) -> void:
	var raw := DistrictCurbs.choose_all(district_seed)
	var forced := {}
	for block: Dictionary in layout["blocks"]:
		if block.has("lot"):
			continue
		var front := _front(block)
		var pick: Dictionary = raw[front["axis"]][front["k"]]
		var label := "seed %d, block %d" % [district_seed, block["block"]]
		if (pick["sides"] as Array).has(front["toward"]):
			var cut: bool = pick["option"] == "cut_in"
			_seen["on a cut-in drawn" if cut else "on a lane drawn"] = true
			_check_kind(t, label, block, layout, cut)
		else:
			forced[[front["axis"], front["k"], front["toward"]]] = true
			_seen[_forced_on(pick)] = true
			_check_kind(t, label, block, layout, true)
	_check_widths(t, district_seed, raw, forced, layout)


## The side of its road the zone of `block` belongs on: `{ axis, k, toward }`, `toward` from the
## road to the block, on the block's front side.
func _front(block: Dictionary) -> Dictionary:
	var out: Vector2 = block["outward"]
	var col: int = block["block"] % 3
	var row: int = block["block"] / 3
	var k := row if out.y != 0.0 else col
	if out == Vector2.DOWN or out == Vector2.RIGHT:
		k += 1
	return { "axis": "down" if out.y != 0.0 else "across", "k": k, "toward": -out }


## What a side parked for a zone was added to, by the road's draw `pick`.
func _forced_on(pick: Dictionary) -> String:
	if pick["option"] == "none":
		return "forced a road with no parking"
	return "forced the other side of a %s" % ("cut-in" if pick["option"] == "cut_in" else "lane")


## The front side of `block` is a cut-in (`cut`: a kerb extension, the zone's floor a notch in it)
## or a parking lane (no extension, no notch).
func _check_kind(
	t: TestContext,
	label: String,
	block: Dictionary,
	layout: Dictionary,
	cut: bool,
) -> void:
	var lane := _front_lane(block)
	var floors := (layout["streets"] as Array).filter(
		func(s: Dictionary) -> bool: return lane.grow(-0.5).intersects(s["rect"]),
	)
	var extended := floors.any(func(s: Dictionary) -> bool: return s["role"] == "kerb")
	t.check(extended == cut, "%s: its front side, a cut-in %s, has an extension %s" % [
		label, cut, extended,
	])
	for zone: Dictionary in layout["zones"]:
		if zone["block"] != block["block"]:
			continue
		for floor_: Dictionary in Curbs.at(layout["streets"], (zone["rect"] as Rect2).get_center()):
			t.check(floor_.get("notch", false) == cut, "%s: the zone's floor, notch %s" % [
				label, floor_.get("notch", false),
			])


## Each road of `layout` parks the sides it drew (`raw`) and those of `forced`, and is as wide.
func _check_widths(
	t: TestContext,
	district_seed: int,
	raw: Dictionary,
	forced: Dictionary,
	layout: Dictionary,
) -> void:
	for axis: String in ["across", "down"]:
		for k in 4:
			var pick: Dictionary = raw[axis][k]
			var label := "seed %d, %s road %d" % [district_seed, axis, k]
			var want: Array = (pick["sides"] as Array) + _added(forced, axis, k)
			var built: Dictionary = layout["curbs"][axis][k]
			t.check(
				built["option"] == pick["option"] and _same_sides(built["sides"], want),
				"%s drew %s and is built %s" % [label, pick, built],
			)
			var wide := Curbs.PLAIN if want.is_empty() else Curbs.DRIVING + Curbs.LANE * want.size()
			t.expect_near(layout["roads"][axis][k], wide, 0.01, "%s: its width" % label)


## Whether the sides `got` are those of `want`, in any order.
func _same_sides(got: Array, want: Array) -> bool:
	return got.size() == want.size() and want.all(
		func(side: Vector2) -> bool: return got.has(side),
	)


## The sides of road `k` of `axis` that `forced` (`[axis, k, side]` keys) parks.
func _added(forced: Dictionary, axis: String, k: int) -> Array:
	return forced.keys().filter(
		func(key: Array) -> bool: return key[0] == axis and key[1] == k,
	).map(func(key: Array) -> Vector2: return key[2])


## The seed reproduces the zones of `layout` and the zones shift no other draw: each block keeps
## its plan, turn, build and lot and each road its choice; a block's column or row grows only along
## the front street of a block without a lot in it, and never shrinks.
func _check_draws(t: TestContext, district_seed: int, layout: Dictionary) -> void:
	var label := "seed %d" % district_seed
	var again := DistrictLayout.compute(district_seed, "")
	t.check(
		str(again["zones"]) == str(layout["zones"]),
		"%s: two builds, two sets of zones" % label,
	)
	var choices := str(DistrictCurbs.choose_all(district_seed))
	var since := StaticLedger.mark()
	StaticLedger.override(WorldGenCurbConfig, &"loading", false)
	var off := DistrictLayout.compute(district_seed, "")
	t.check(str(DistrictCurbs.choose_all(district_seed)) == choices, "%s: the draws moved" % label)
	StaticLedger.put_back(since)
	t.check(str(off["curbs"]) == choices, "%s: loading off, the roads are not as drawn" % label)
	t.check(off["zones"].is_empty(), "%s: loading off, %d zones" % [label, off["zones"].size()])
	for i in 9:
		var block: Dictionary = layout["blocks"][i]
		var plain: Dictionary = off["blocks"][i]
		for key: String in ["plan", "turn", "tower_seed", "size", "front", "lot"]:
			t.check(
				str(block.get(key)) == str(plain.get(key)),
				"%s: block %d's %s changed with the zones" % [label, i, key],
			)
		_check_grown(t, "%s, block %d" % [label, i], layout, off, i)


## Block `i` of `layout` is no smaller than in the district without zones (`off`), and longer along
## x or y only when a block without a lot in its column or row fronts a street along that way.
func _check_grown(
	t: TestContext,
	label: String,
	layout: Dictionary,
	off: Dictionary,
	i: int,
) -> void:
	var grown: Vector2 = layout["blocks"][i]["area"].size - off["blocks"][i]["area"].size
	t.check(grown.x > -0.01 and grown.y > -0.01, "%s shrank by %s" % [label, grown])
	for axis in 2:
		if grown[axis] < 0.01:
			continue
		_seen["by a grown block"] = true
		var mates := (layout["blocks"] as Array).filter(
			func(other: Dictionary) -> bool: return _track(other["block"], axis) == _track(i, axis),
		)
		t.check(
			mates.any(
				func(other: Dictionary) -> bool:
					return not other.has("lot") and other["outward"][1 - axis] != 0.0,
			),
			"%s grew %s along axis %d for no block's front street" % [label, grown, axis],
		)


## The column (`axis` 0) or row (1) of block `block`.
func _track(block: int, axis: int) -> int:
	return block % 3 if axis == 0 else floori(block / 3.0)


## No sidewalk floor of a district with zones is a sliver: cutting the sidewalk behind a notch
## cuts that strip alone. And no block sidewalk is curbed against more sidewalk: none behind a
## kerb extension (P19).
func _check_floors(t: TestContext) -> void:
	var thin: Array = []
	var curbed: Array = []
	var floors := 0
	for district_seed in range(1, FLOOR_SWEEP + 1):
		var walks := (DistrictLayout.compute(district_seed, "")["streets"] as Array).filter(
			func(floor_: Dictionary) -> bool: return floor_["kind"] == "sidewalk",
		)
		floors += walks.size()
		for floor_: Dictionary in walks:
			var rect: Rect2 = floor_["rect"]
			if minf(rect.size.x, rect.size.y) < THINNEST - 0.01:
				thin.append([district_seed, floor_["role"], rect])
			if floor_["role"] == "block":
				for other: Dictionary in _curbed_against(floor_, walks):
					curbed.append([district_seed, rect, other["role"], other["rect"]])
	t.require(floors > FLOOR_SWEEP * 100, "premise: %d sidewalk floors swept" % floors)
	t.check(thin.is_empty(), "%d sidewalk floors thinner than %.0f px, the first: %s" % [
		thin.size(), THINNEST, thin.slice(0, 3),
	])
	t.check(curbed.is_empty(), "%d curbs between block sidewalk and sidewalk, the first: %s" % [
		curbed.size(), curbed.slice(0, 3),
	])


## The floors of `walks` lying past a curbed side of the sidewalk floor `floor_`.
func _curbed_against(floor_: Dictionary, walks: Array) -> Array:
	var out: Array = []
	for side: Vector2 in floor_["edges"]:
		out.append_array(
			walks.filter(
				func(other: Dictionary) -> bool:
					return Curbs.beside(other["rect"], floor_["rect"], side.y != 0.0) == side,
			)
		)
	return out


## A front door strip tuned too short to reach its zone's lane still has the zone beside it: every
## block gets one, `MARGIN` along the curb from the door, and the layout is done.
func _check_short_strips(t: TestContext) -> void:
	var since := StaticLedger.mark()
	StaticLedger.override(WorldGenStreetConfig, &"streetlight_door_strip_reach", SHORT_REACH)
	for district_seed in range(1, 6):
		var layout := DistrictLayout.compute(district_seed, "")
		for zone: Dictionary in layout["zones"]:
			var block: Dictionary = layout["blocks"][zone["block"]]
			var along := 0 if (block["outward"] as Vector2).y != 0.0 else 1
			var door: Vector2 = (block["corner"] as Vector2) + block["front"]
			var rect: Rect2 = zone["rect"]
			var clear := maxf(rect.position[along] - door[along], door[along] - rect.end[along])
			t.check(clear >= MARGIN, "seed %d, block %d: the zone %s is before its door" % [
				district_seed, zone["block"], rect,
			])
		var lots: int = layout["lots"].size()
		t.expect_eq(layout["zones"].size(), 9 - lots, "seed %d: zones" % district_seed)
	StaticLedger.put_back(since)


## With the switch off the layout is the one built before there were zones, curbs and all; with
## curbside parking off there are none either.
func _check_off(t: TestContext) -> void:
	var since := StaticLedger.mark()
	StaticLedger.override(WorldGenCurbConfig, &"loading", false)
	for district_seed: int in BEFORE:
		t.check(
			_curbs_of(DistrictLayout.compute(district_seed, "")) == BEFORE[district_seed],
			"seed %d: loading off, the layout is not the one built before" % district_seed,
		)
	StaticLedger.put_back(since)
	StaticLedger.override(WorldGenCurbConfig, &"enabled", false)
	var plain := DistrictLayout.compute(1, "")
	StaticLedger.put_back(since)
	t.check(
		plain["zones"].is_empty() and plain["bays"].is_empty(),
		"curbs off, but there are zones",
	)


## A fingerprint of the layout `layout` with its curbside parking.
func _curbs_of(layout: Dictionary) -> int:
	var parts: Array = [str(Digest.of(layout))]
	for key: String in ["curbs", "bays", "bay_bands", "bay_sides"]:
		parts.append(str(layout[key]))
	return "|".join(parts).hash()


## The zones of a built district are published after its other bays, as the layout has them, on
## parking asphalt, off the towers' own door strips, and no lamp or clutter stands in one or in its
## door band.
func _check_built(t: TestContext, district_seed: int, district: Node2D) -> void:
	var label := "seed %d" % district_seed
	var layout := DistrictLayout.compute(district_seed, "")
	var bays := DistrictReads.get_bays(district)
	var zones := bays.filter(func(bay: Dictionary) -> bool: return bay["kind"] == "loading")
	var want: int = layout["zones"].size()
	t.require(want > 0 and zones.size() == want, "%s: %d zones read" % [label, zones.size()])
	t.check(
		bays.slice(bays.size() - zones.size()) == zones,
		"%s: the zones do not come last" % label,
	)
	var world := _world_of(district)
	t.check(world["things"].size() > 20, "%s: only %d lamps and clutter" % [
		label, world["things"].size(),
	])
	var streets: Array = world["streets"]
	var first: Rect2 = layout["streets"][0]["rect"]
	var moved: Vector2 = (streets[0]["rect"] as Rect2).position - first.position
	for i in mini(zones.size(), want):
		var at := "%s: the zone of block %d" % [label, zones[i]["block"]]
		_check_record(t, at, zones[i], layout["zones"][i], moved)
		_check_standing(t, at, zones[i], world)


## What of the built `district` its zones are checked against: `{ streets, strips, things }`, the
## street floors, the towers' own door strips and the footprint of every street lamp and piece of
## clutter, `[name, rect]`.
func _world_of(district: Node2D) -> Dictionary:
	var strips: Array = []
	for tower: Dictionary in DistrictReads.get_towers(district):
		for zone: Dictionary in StreetLamps.door_zones(
			WorldGen.get_rooms(tower["node"]),
			WorldGen.get_openings(tower["node"]),
		):
			strips.append(zone["strip"])
	var things: Array = []
	for lamp: Dictionary in WorldGen.get_streetlights(district):
		things.append(["lamp", Lots.footprint(lamp["node"])])
	for piece: Dictionary in WorldGen.get_clutter(district):
		things.append([piece["key"], Lots.footprint(piece["node"])])
	return {
		"streets": DistrictReads.get_district_street(district),
		"strips": strips,
		"things": things,
	}


## The published zone `zone` lies on parking asphalt of the built district `world` (`_world_of`),
## off every door strip, with nothing standing in it or its door band.
func _check_standing(t: TestContext, at: String, zone: Dictionary, world: Dictionary) -> void:
	var floors := Curbs.at(world["streets"], zone["center"])
	t.check(
		floors.size() == 1 and floors[0]["role"] == "curb_lane",
		"%s is not on parking asphalt" % at,
	)
	var rect: Rect2 = zone["rect"]
	for strip: Rect2 in world["strips"]:
		t.check(not rect.grow(MARGIN - 0.01).intersects(strip), "%s is by the door strip %s" % [
			at, strip,
		])
	for thing: Array in world["things"]:
		t.check(
			not rect.intersects(thing[1]) and not _band(zone).intersects(thing[1]),
			"%s: a %s stands at %s in it or its band" % [at, thing[0], thing[1]],
		)


## The published zone `got` is the layout's `want` moved by `moved`: a bay's record, its corners the
## two on the curb first, then the road side's beside the second and beside the first.
func _check_record(
	t: TestContext,
	at: String,
	got: Dictionary,
	want: Dictionary,
	moved: Vector2,
) -> void:
	var rect: Rect2 = want["rect"]
	t.check(
		(got["rect"] as Rect2).is_equal_approx(Rect2(rect.position + moved, rect.size)),
		"%s: rect %s" % [at, got["rect"]],
	)
	t.check(
		(got["center"] as Vector2).is_equal_approx(rect.get_center() + moved),
		"%s: center" % at,
	)
	t.expect_eq(got.keys().size(), 9, "%s: keys %s" % [at, got.keys()])
	for key: String in ["facing", "block", "road"]:
		t.check(got.get(key) == want[key], "%s: %s" % [at, key])
	t.expect_eq(got.get("variant"), "loading", "%s: variant" % at)
	t.expect_eq(got.get("angle"), 90, "%s: angle" % at)
	var corners: PackedVector2Array = got["corners"]
	if not t.require(corners.size() == 4, "%s: four corners" % at):
		return
	var shape := Lots.shape(got)
	var half := Curbs.kerb_of(got) * Curbs.LANE * 0.5
	var center: Vector2 = got["center"]
	t.check(
		(shape["back"] as Vector2).is_equal_approx(center + half)
			and (shape["mouth"] as Vector2).is_equal_approx(center - half)
			and is_equal_approx(shape["width"], LENGTH),
		"%s: its corners %s are not its rect's, the curb's first" % [at, corners],
	)


## The door band of the published zone `zone`: its length along the curb by `DOOR_BAND` over the
## sidewalk past its kerb side.
func _band(zone: Dictionary) -> Rect2:
	var rect: Rect2 = zone["rect"]
	var kerb := Curbs.kerb_of(zone)
	if kerb.x != 0.0:
		var x := rect.end.x if kerb.x > 0.0 else rect.position.x - DOOR_BAND
		return Rect2(x, rect.position.y, DOOR_BAND, rect.size.y)
	var y := rect.end.y if kerb.y > 0.0 else rect.position.y - DOOR_BAND
	return Rect2(rect.position.x, y, rect.size.x, DOOR_BAND)
