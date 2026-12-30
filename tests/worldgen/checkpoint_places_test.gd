extends GameTest
## Security checkpoints (#344), count and places: 0 to 8 of them (default 3) stand at ends of the
## four roads between blocks, drawn from the seed, the same for the same seed. With none, or with
## the switch `worldgen.checkpoints` off, the district is the one built without them, node for node,
## and a lone house has none. With them, all but the shells and the checkpoints' own ground is as it
## was without. Read through `DistrictLayout.compute` (`checkpoints`) and
## `DistrictReads.get_checkpoints` of a built district.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const Digest := preload("res://tests/_worldgen/layout_digest.gd")
const SEEDS := [1, 2, 3, 4, 5, 6]
## The layout's keys that checkpoints add to or change.
const THEIRS := ["shells", "landings", "checkpoints", "checkpoint_floors", "checkpoint_backs"]


func describe() -> Dictionary:
	return {
		"name": "A district has as many checkpoints as set, at road ends drawn from its seed",
		"description": "Counts 0 to 8 give that many distinct ends of the roads between blocks, "
			+ "the same for a seed; none leaves the district as it was, some change only the "
			+ "shells and their own ground, and a lone house has none.",
		"tags": ["worldgen", "district", "checkpoint"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	_check_default(t)
	await _check_built(t)
	_check_counts(t)
	_check_clamped(t)
	await _check_none(t)
	await _check_untouched(t)
	_check_lone_house(t)


## Every seed at every count: that many places, each an end of a road between blocks, twice alike.
func _check_counts(t: TestContext) -> void:
	var drawn := {}
	for district_seed: int in SEEDS:
		var kept: Array = []
		for count in Checkpoints.PLACES + 1:
			StaticLedger.override(WorldGenCheckpointConfig, &"count", count)
			var records: Array = DistrictLayout.compute(district_seed, "")["checkpoints"]
			var at := "seed %d, count %d" % [district_seed, count]
			t.check(records.size() == count, "%s: %d checkpoints" % [at, records.size()])
			_check_ends(t, at, records)
			var places := records.map(func(r: Dictionary) -> int: return r["place"])
			t.check(
				kept.all(func(place: int) -> bool: return places.has(place)),
				"%s: places %s have lost one of %s" % [at, places, kept],
			)
			kept = places
			t.check(
				records == DistrictLayout.compute(district_seed, "")["checkpoints"],
				"%s: a second layout differs" % at,
			)
			if count == 3:
				drawn[str(Checkpoints.ends(records))] = true
	t.check(drawn.size() > 1, "every seed drew the same places: %s" % [drawn.keys()])


## A count past either end is the nearest there is.
func _check_clamped(t: TestContext) -> void:
	for pair: Array in [[12, Checkpoints.PLACES], [-1, 0]]:
		StaticLedger.override(WorldGenCheckpointConfig, &"count", pair[0])
		var records: Array = DistrictLayout.compute(SEEDS[0], "")["checkpoints"]
		t.check(records.size() == pair[1], "count %d: %d checkpoints" % [pair[0], records.size()])
	StaticLedger.override(WorldGenCheckpointConfig, &"count", 3)


## The places of `records` are distinct, 0 to 7, and each the end of an inner road it lies along.
func _check_ends(t: TestContext, at: String, records: Array) -> void:
	var places := records.map(func(r: Dictionary) -> int: return r["place"])
	t.check(Checkpoints.distinct(places).size() == places.size(), "%s: places %s" % [at, places])
	var ends := Checkpoints.ends(records)
	t.check(Checkpoints.distinct(ends).size() == ends.size(), "%s: road ends %s" % [at, ends])
	for record: Dictionary in records:
		var place: int = record["place"]
		var out: Vector2 = record["outward"]
		t.check(place >= 0 and place < Checkpoints.PLACES, "%s: place %d" % [at, place])
		var along_y: bool = record["road"] in Checkpoints.INNER_ROADS_ALONG_Y
		var along_x: bool = record["road"] in Checkpoints.INNER_ROADS_ALONG_X
		t.check(along_y or along_x, "%s: road %d is no inner road" % [at, record["road"]])
		t.check(
			out in ([Vector2.UP, Vector2.DOWN] if along_y else [Vector2.LEFT, Vector2.RIGHT]),
			"%s: road %d leaves the district %s" % [at, record["road"], out],
		)


## Three unless set otherwise.
func _check_default(t: TestContext) -> void:
	var records: Array = DistrictLayout.compute(SEEDS[0], "")["checkpoints"]
	t.check(records.size() == 3, "%d checkpoints by default" % records.size())


## A built district publishes its checkpoints, a copy each time.
func _check_built(t: TestContext) -> void:
	var district := WorldGen.generate_district(SEEDS[0], "", District.ENTRANCE, t.world)
	var records := DistrictReads.get_checkpoints(district)
	t.check(records.size() == 3, "%d checkpoints published" % records.size())
	if records.size() == 3:
		records[0]["place"] = 99
		t.check(
			DistrictReads.get_checkpoints(district)[0]["place"] != 99,
			"a change to what was read reached the district",
		)
	district.queue_free()
	await t.frames(2)


## Count 0 and the switch off build the same district, and it is what a district with checkpoints
## is but for them: no other draw shifts.
func _check_none(t: TestContext) -> void:
	for district_seed: int in [SEEDS[0], SEEDS[1]]:
		StaticLedger.override(WorldGenCheckpointConfig, &"count", 0)
		var none := await _digest(t, district_seed)
		StaticLedger.override(WorldGenCheckpointConfig, &"count", 3)
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
		var off := await _digest(t, district_seed)
		var at := "seed %d" % district_seed
		t.check(off["records"] == 0 and none["records"] == 0, "%s: records with none" % at)
		t.check(none["layout"] == off["layout"], "%s: the layout differs, 0 and off" % at)
		var difference := District.first_difference(none["tree"], off["tree"])
		t.check(difference == "", "%s: count 0 and off differ: %s" % [at, difference])
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", true)


## What the district of `district_seed` is built as: `{ layout, tree, records }`.
func _digest(t: TestContext, district_seed: int) -> Dictionary:
	var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
	var out := {
		"layout": Digest.seed_of(district_seed),
		"tree": District.digest(district),
		"records": DistrictReads.get_checkpoints(district).size(),
	}
	district.queue_free()
	await t.frames(2)
	return out


## With 3 checkpoints and with all of them, every other part of the layout and of the built district
## is what it is with the switch off.
func _check_untouched(t: TestContext) -> void:
	for district_seed: int in [SEEDS[0], SEEDS[1]]:
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
		var off := await _rest(t, district_seed)
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", true)
		for count: int in [3, Checkpoints.PLACES]:
			StaticLedger.override(WorldGenCheckpointConfig, &"count", count)
			var on := await _rest(t, district_seed)
			_check_same(t, "seed %d, count %d" % [district_seed, count], on, off)
		StaticLedger.override(WorldGenCheckpointConfig, &"count", 3)


## What of the district of `district_seed` is no checkpoint's: `{ layout, tree, placed }`.
func _rest(t: TestContext, district_seed: int) -> Dictionary:
	var layout := DistrictLayout.compute(district_seed, "")
	var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
	var tree := PackedStringArray()
	for line: String in District.digest(district):
		if not line.begins_with("/Shell ") and not line.begins_with("/Checkpoint "):
			tree.append(line)
	var out := { "layout": layout, "tree": tree, "placed": _placed(district) }
	district.queue_free()
	await t.frames(2)
	return out


## What `district` publishes as placed, its nodes left out.
func _placed(district: Node2D) -> Dictionary:
	return _plain({
		"towers": DistrictReads.get_towers(district),
		"lamps": WorldGen.get_streetlights(district),
		"clutter": WorldGen.get_clutter(district),
		"lots": DistrictReads.get_lots(district),
		"lot lamps": DistrictReads.get_lot_lamps(district),
		"bays": DistrictReads.get_bays(district),
	})


## `value` with every object in it replaced by nothing, so two builds' records compare.
func _plain(value: Variant) -> Variant:
	if value is Object:
		return null
	if value is Array:
		return (value as Array).map(_plain)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	return value


func _check_same(t: TestContext, at: String, on: Dictionary, off: Dictionary) -> void:
	var layout: Dictionary = on["layout"]
	var closed: Dictionary = off["layout"]
	for key: String in closed:
		if not THEIRS.has(key):
			t.check(layout[key] == closed[key], "%s: the layout's %s changed" % [at, key])
	var landings: Array = closed["landings"]
	t.check(layout["landings"].slice(0, landings.size()) == landings, "%s: a keepout is lost" % at)
	for key: String in off["placed"]:
		t.check(on["placed"][key] == off["placed"][key], "%s: the %s changed" % [at, key])
	var difference := District.first_difference(on["tree"], off["tree"])
	t.check(difference == "", "%s: the built district changed: %s" % [at, difference])


func _check_lone_house(t: TestContext) -> void:
	var house := WorldGen.generate(SEEDS[0], "", District.ENTRANCE, t.world)
	t.check(DistrictReads.get_checkpoints(house).is_empty(), "a lone house has checkpoints")
	t.check(DistrictReads.get_checkpoints(null).is_empty(), "no district has checkpoints")
