extends GameTest
## What a curb bay keeps clear (#297, `docs/parking.md` P13 to P18): a bay of each variant is at
## least its size along the curb and a lane across, inside its parking lane or notch, off every
## crossing and landing, the junction approach (the crossing and `approach` from the junction), a
## lot driveway's mouth, a tower's door zone and any tower body its door band would meet; no lamp or
## clutter stands in a bay or its door band; groups of bays hold one to three with gaps between, and
## `fill` lays one of each variant where the room allows. Read through `DistrictLayout.compute` (the
## geometry, many seeds) and built districts (`DistrictReads`, `WorldGen.get_streetlights` /
## `get_clutter`, the towers' own doorways).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
## The seeds whose layouts are swept, and the built ones (lanes, notches and lots by the roads).
const SWEEP := 30
const BUILT := [4, 8, 19]
## The longest each variant is along the curb, the least a bay is across it (the lane's width).
const LENGTHS := { "compact": 250.0, "standard": 280.0, "large": 320.0 }
## The junction approach from a junction's edge: the crossing (58) and the approach beyond it (60).
const APPROACH := 118.0
## A car's kerb-side door reaches 54.06 px out; the band over the sidewalk is a little more.
const DOOR_BAND := 55.0
## The seeds the variant guarantee is swept over (P16): every parked side of each.
const VARIANT_SWEEP := 80
## The room a side's three variants take with the widest gap between two groups, and so the
## room `fill` surely lays all three in (a gap of 180 between the groups of two bays).
const ROOM_FOR_ALL := 1400.0
const GAP_MIN := 80.0
const GAP_MAX := 180.0
## A tower's wall stands this far (half its 12 px) past its rooms; its podium pieces lie outside.
const TOWER_WALL := 6.0


func describe() -> Dictionary:
	return {
		"name": "Curb bays keep clear of crossings, approaches, driveways, doors and furniture",
		"description": "Each variant at least its size, inside its lane or notch; off every "
			+ "crossing, landing, junction approach, driveway mouth, door zone and tower body in "
			+ "reach of its door band; no lamp or clutter in a bay or its door band; groups and "
			+ "gaps; one of each variant where the room allows.",
		"tags": ["worldgen", "district", "street", "parking", "curb", "keepout"],
		"timeout": 300.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.set_static(WorldGenCurbConfig, &"enabled", true)


func run(t: TestContext) -> void:
	var seen := { "variants": {}, "notch": 0, "lane": 0, "mouths": 0 }
	for district_seed in range(1, SWEEP + 1):
		var layout := DistrictLayout.compute(district_seed, "")
		_check_layout(t, "seed %d" % district_seed, layout, seen)
	for variant: String in LENGTHS:
		t.check(seen["variants"].has(variant), "no %s bay in %d seeds" % [variant, SWEEP])
	t.check(seen["notch"] > 0, "premise: no bay in a notch in %d seeds" % SWEEP)
	t.check(seen["lane"] > 0, "premise: no bay in a parking lane in %d seeds" % SWEEP)
	t.check(seen["mouths"] > 0, "premise: no driveway mouth by a parked side in %d seeds" % SWEEP)
	_check_controls(t)
	_check_fill(t)
	_check_variants(t)
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_built(t, "seed %d" % district_seed, district)
		district.queue_free()
		await t.frames(2)


## Every bay of `layout`: its size, floor, and what it keeps off; the groups' gaps.
func _check_layout(t: TestContext, label: String, layout: Dictionary, seen: Dictionary) -> void:
	var streets: Array = layout["streets"]
	var junctions := Curbs.of_role(streets, "junction").map(
		func(j: Dictionary) -> Rect2: return (j["rect"] as Rect2).grow(APPROACH),
	)
	var landings: Array = layout["landings"]
	for bay: Dictionary in layout["bays"]:
		var rect: Rect2 = bay["rect"]
		var at := "%s: the %s bay at %s" % [label, bay["variant"], rect.position]
		seen["variants"][bay["variant"]] = true
		_check_size(t, at, bay)
		seen["notch" if _in_notch(streets, rect) else "lane"] += 1
		_check_inside(t, at, rect, streets)
		for blocked: Rect2 in landings + junctions:
			t.check(
				not Lots.meet(rect, blocked),
				"%s meets a crossing or approach %s" % [at, blocked],
			)
		seen["mouths"] += _check_mouths(t, at, bay, layout["lots"])
	_check_groups(t, label, layout["bays"])


## A bay is at least its variant's length along the curb and a lane across it.
func _check_size(t: TestContext, at: String, bay: Dictionary) -> void:
	var rect: Rect2 = bay["rect"]
	var along := maxf(rect.size.x, rect.size.y)
	var across := minf(rect.size.x, rect.size.y)
	t.check(LENGTHS.has(bay["variant"]), "%s: variant %s" % [at, bay["variant"]])
	t.check(along >= LENGTHS.get(bay["variant"], INF) - 0.01, "%s is %s along" % [at, along])
	t.check(across >= Curbs.LANE - 0.01, "%s is %s across" % [at, across])
	t.check(bay["kind"] == "curb", "%s is kind %s" % [at, bay["kind"]])


## The bay lies wholly on parking-lane asphalt (a lane's floor, or a notch's): its corners and
## middle, pulled in a pixel, are on floors of role `curb_lane`.
func _check_inside(t: TestContext, at: String, rect: Rect2, streets: Array) -> void:
	var inner := rect.grow(-1.0)
	var points: Array[Vector2] = [
		inner.position,
		inner.end,
		Vector2(inner.position.x, inner.end.y),
		Vector2(inner.end.x, inner.position.y),
		inner.get_center(),
	]
	for p in points:
		var floors := Curbs.at(streets, p)
		t.check(
			floors.size() == 1 and floors[0]["role"] == "curb_lane",
			"%s: its point %s is on %s" % [
				at,
				p,
				floors.map(func(f: Dictionary) -> String: return f["role"]),
			],
		)


## Whether the bay `rect` lies in a notch (an asphalt floor cut into a kerb extension).
func _in_notch(streets: Array, rect: Rect2) -> bool:
	var floors := Curbs.at(streets, rect.get_center())
	return floors.size() == 1 and floors[0].get("notch", false)


## The bay keeps off the lot driveway mouths of its district, each extended across the parking
## lane; how many mouths lie by its side of its road.
func _check_mouths(t: TestContext, at: String, bay: Dictionary, lots: Array) -> int:
	var by := 0
	for lot: Dictionary in lots:
		var mouth: Rect2 = lot["mouth"]
		var street: Vector2 = lot["street"]
		var past := street * (Curbs.SIDEWALK + Curbs.LANE)
		var out := mouth.merge(Rect2(mouth.position + past, mouth.size))
		t.check(
			not Lots.meet(bay["rect"], out),
			"%s is in the mouth of block %d's lot" % [at, lot["block"]],
		)
		if bay["block"] == lot["block"]:
			by += 1
	return by


## Groups: along one side the bays stand in groups of one to three, adjacent bays touching and two
## groups at least `GAP_MIN` apart.
func _check_groups(t: TestContext, label: String, bays: Array) -> void:
	var by_lane := {}
	for bay: Dictionary in bays:
		var rect: Rect2 = bay["rect"]
		var along_x: bool = bay["facing"].x != 0.0
		var key := [bay["road"], bay["facing"], rect.position.y if along_x else rect.position.x]
		if not by_lane.has(key):
			by_lane[key] = []
		var from := rect.position.x if along_x else rect.position.y
		by_lane[key].append([from, rect.size.x if along_x else rect.size.y])
	for key: Array in by_lane:
		var runs: Array = by_lane[key]
		runs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var size := 1
		for i in range(1, runs.size()):
			var gap: float = runs[i][0] - (runs[i - 1][0] + runs[i - 1][1])
			if gap < 0.5:
				size += 1
				t.check(size <= 3, "%s: road %s has a group of %d bays" % [label, key[0], size])
			else:
				size = 1
				t.check(
					gap >= GAP_MIN - 0.5,
					"%s: road %s: two groups %.1f apart" % [label, key[0], gap],
				)


## `fill` lays one of each variant where the room allows: along a stretch of `ROOM_FOR_ALL` every
## variant stands, groups of one to three, a gap of at least `GAP_MIN` between two, all inside the
## stretch; along one too short for a bay, none.
func _check_fill(t: TestContext) -> void:
	for draw in 20:
		var rng := DistrictLayout.rng_keyed(["curb-fill", draw])
		var required := DistrictCurbs.VARIANTS.duplicate()
		var groups := DistrictCurbs.fill(Vector2(100.0, 100.0 + ROOM_FOR_ALL), required, rng)
		var variants := {}
		var last := -INF
		for group: Dictionary in groups:
			t.check(
				group["variants"].size() in [1, 2, 3],
				"draw %d: a group of %s" % [draw, group["variants"]],
			)
			t.check(
				group["from"] >= 100.0 - 0.01 and group["to"] <= 100.0 + ROOM_FOR_ALL + 0.01,
				"draw %d: a group leaves its stretch" % draw,
			)
			t.check(
				group["from"] - last >= GAP_MIN - 0.5,
				"draw %d: two groups %.1f apart" % [draw, group["from"] - last],
			)
			last = group["to"]
			for variant: String in group["variants"]:
				variants[variant] = true
		for variant: String in LENGTHS:
			t.check(
				variants.has(variant),
				"draw %d: no %s bay in %s px" % [draw, variant, ROOM_FOR_ALL],
			)
		t.check(required.is_empty(), "draw %d: %s still wanted" % [draw, required])
	var short := DistrictCurbs.fill(
		Vector2(0.0, 249.0),
		DistrictCurbs.VARIANTS.duplicate(),
		DistrictLayout.rng_keyed(["curb-fill-short"]),
	)
	t.check(short.is_empty(), "a bay laid along 249 px: %s" % [short])


## P16, the guarantee: every parked side whose free stretches can hold one bay of each variant (the
## three lengths split over the stretches, each stretch's share side by side in one group) has all
## three, whatever the groups' gaps (80 seeds; a side that cannot is not held to it, and some do).
func _check_variants(t: TestContext) -> void:
	var allowed := 0
	var lacking := 0
	for district_seed in range(1, VARIANT_SWEEP + 1):
		var layout := DistrictLayout.compute(district_seed, "")
		for side: Dictionary in layout["bay_sides"]:
			if not _holds_all(side["free"]):
				continue
			allowed += 1
			var missing := LENGTHS.keys().filter(
				func(variant: String) -> bool: return not (side["variants"] as Array).has(variant),
			)
			lacking += 1 if not missing.is_empty() else 0
			t.check(
				missing.is_empty(),
				"seed %d: road %d side %s lacks %s in stretches %s" % [
					district_seed, side["road"], side["toward"], missing, side["free"],
				],
			)
	t.check(allowed > 0, "premise: no side with room for all three variants in the sweep")
	GameLog.say("curb variants: %d sides with room for all three, %d lacking" % [allowed, lacking])


## Whether the three variants can be shared out over the stretches `free` (lengths): each stretch
## takes the variants given to it side by side, so their lengths sum to no more than the stretch.
func _holds_all(free: Array) -> bool:
	var lengths: Array = LENGTHS.values()
	for code in int(pow(free.size(), lengths.size())):
		var used := []
		used.resize(free.size())
		used.fill(0.0)
		var rest := code
		for length: float in lengths:
			used[rest % free.size()] += length
			rest /= free.size()
		var fits := true
		for i in free.size():
			fits = fits and used[i] <= free[i] + 0.001
		if fits:
			return true
	return false


## The checks catch what they should: a rect across a bay is found in it, and one on a junction's
## approach on the approach.
func _check_controls(t: TestContext) -> void:
	var layout := DistrictLayout.compute(4, "")
	var bay: Dictionary = layout["bays"][0]
	var rect: Rect2 = bay["rect"]
	t.check(Lots.meet(rect.grow(-5.0), rect), "control: a rect in a bay is not found in it")
	var junction: Dictionary = Curbs.of_role(layout["streets"], "junction")[0]
	var approach: Rect2 = (junction["rect"] as Rect2).grow(APPROACH - 5.0)
	t.check(
		Lots.meet(approach, (junction["rect"] as Rect2).grow(APPROACH)),
		"control: the approach",
	)
	t.check(layout["bay_bands"].size() == layout["bays"].size(), "a door band for every bay")


## Built: no bay in a door zone of any tower, no bay whose door band meets a tower's body, and no
## lamp or clutter in a bay or its band.
func _check_built(t: TestContext, label: String, district: Node2D) -> void:
	var bays := DistrictReads.get_bays(district).filter(
		func(bay: Dictionary) -> bool: return bay["kind"] == "curb",
	)
	t.require(bays.size() > 10, "%s: %d curb bays" % [label, bays.size()])
	var strips: Array[Rect2] = []
	var bodies: Array[Rect2] = []
	for tower: Dictionary in DistrictReads.get_towers(district):
		for zone: Dictionary in StreetLamps.door_zones(
			WorldGen.get_rooms(tower["node"]),
			WorldGen.get_openings(tower["node"]),
		):
			strips.append(zone["strip"])
		bodies.append((tower["rect"] as Rect2).grow(TOWER_WALL))
		for piece: Node2D in tower["podium"]:
			bodies.append(Lots.footprint(piece))
	var things: Array = []
	for lamp: Dictionary in WorldGen.get_streetlights(district):
		things.append(["lamp", Lots.footprint(lamp["node"])])
	for piece: Dictionary in WorldGen.get_clutter(district):
		things.append([piece["key"], Lots.footprint(piece["node"])])
	t.check(things.size() > 20, "%s: only %d lamps and clutter" % [label, things.size()])
	for bay: Dictionary in bays:
		var band := _band(bay)
		var at := "%s: the bay at %s" % [label, (bay["rect"] as Rect2).position]
		for strip in strips:
			t.check(not Lots.meet(bay["rect"], strip), "%s is in a door zone %s" % [at, strip])
		for body in bodies:
			t.check(
				not Lots.meet(band, body),
				"%s: its door band meets a tower body %s" % [at, body],
			)
		for thing: Array in things:
			t.check(
				not Lots.meet(thing[1], bay["rect"]) and not Lots.meet(thing[1], band),
				"%s: a %s stands at %s in it or its band" % [at, thing[0], thing[1]],
			)
	var probe := Rect2((bays[0]["rect"] as Rect2).get_center() - Vector2(4, 4), Vector2(8, 8))
	t.check(Lots.meet(probe, bays[0]["rect"]), "control: a piece in a bay is not found in it")


## The door band of `bay` (a published record): its length along the curb by `DOOR_BAND` over the
## sidewalk past it. The kerb side is the way a quarter turn clockwise from `facing`.
func _band(bay: Dictionary) -> Rect2:
	var rect: Rect2 = bay["rect"]
	var facing: Vector2 = bay["facing"]
	var kerb := Vector2(-facing.y, facing.x)
	if kerb.x != 0.0:
		return Rect2(
			rect.end.x if kerb.x > 0.0 else rect.position.x - DOOR_BAND,
			rect.position.y,
			DOOR_BAND,
			rect.size.y,
		)
	return Rect2(
		rect.position.x,
		rect.end.y if kerb.y > 0.0 else rect.position.y - DOOR_BAND,
		rect.size.x,
		DOOR_BAND,
	)
