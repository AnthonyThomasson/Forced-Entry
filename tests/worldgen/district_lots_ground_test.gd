extends GameTest
## The ground of a parking lot (#295): its asphalt is street floor (the street light layer, no sound
## surface, the district's tile grid) cut to at most `tile_max` on a side, covering the lot and no
## other floor under it; its driveway is sidewalk with no curb on its road side; both lie inside
## `district_bounds`; on the baked nav map a path runs from the driveway to every bay; and no
## civilian is stood in a lot at the start of a match. Seed 30's district has a lot of every
## position, one of them the house's block's. Read through `DistrictReads` and `NavBuilder`.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const SEED := 30
## The most a street floor is on a side (px).
const TILE_MAX := 360.0
const CIVILIANS := 100
## A route ends within this of the bay's centre (px).
const ARRIVES := 8.0
## The grid a lot is sampled on (px).
const STEP := 20.0


func describe() -> Dictionary:
	return {
		"name": "A parking lot is street asphalt, walkable from its driveway to every bay",
		"description": "Lot floors are lit street floors cut small, the driveway has no road-side "
			+ "curb, a path runs to each bay and no civilian starts in a lot.",
		"tags": ["worldgen", "district", "parking", "lot", "navigation", "street"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": CIVILIANS },
	)


## No civilian stands in a lot as the match starts.
func _check_civilians(t: TestContext, lots: Array) -> void:
	var civilians: Array = t.world.match_handle.crowd.civilians
	if not t.require(civilians.size() == CIVILIANS, "premise: %d civilians" % civilians.size()):
		return
	for civ: Node2D in civilians:
		for lot: Dictionary in lots:
			t.check(
				not (lot["rect"] as Rect2).grow(-8.0).has_point(civ.global_position),
				"a civilian starts in the lot of block %d at %s"
					% [lot["block"], civ.global_position.round()],
			)


## Lot floors cover the lot, lie in it, are small street floors on the district's tile grid and
## have no other floor under them.
func _check_floors(t: TestContext, at: String, lot: Dictionary, streets: Array) -> void:
	var rect: Rect2 = lot["rect"]
	var grid := _grid(streets[0])
	var mine := 0
	for piece: Dictionary in streets:
		var floor_rect: Rect2 = piece["rect"]
		if piece["kind"] != "lot" or piece["block"] != lot["block"]:
			t.check(
				not Lots.meet(floor_rect, rect),
				"%s: a %s floor at %s lies under it" % [at, piece["kind"], floor_rect],
			)
			continue
		mine += 1
		var node: Node2D = piece["node"]
		t.check(
			rect.grow(0.5).encloses(floor_rect),
			"%s: its floor %s leaves it" % [at, floor_rect],
		)
		t.check(
			floor_rect.size.x <= TILE_MAX + 0.5 and floor_rect.size.y <= TILE_MAX + 0.5,
			"%s: a floor of %s is over %.0f px" % [at, floor_rect.size, TILE_MAX],
		)
		t.check(
			node.is_street() and not node.sound_surface,
			"%s: %s is not a street floor" % [at, node.name],
		)
		t.check(node.art_opts["kind"] == "asphalt", "%s: %s is no asphalt" % [at, node.name])
		t.check(_grid(piece).distance_to(grid) < 0.1, "%s: %s is off the grid" % [at, node.name])
	t.check(mine > 0, "%s has no floor" % at)
	var bare := 0
	var x := rect.position.x + 1.0
	while x < rect.end.x:
		var y := rect.position.y + 1.0
		while y < rect.end.y:
			bare += 0 if District.covered(streets, Vector2(x, y), "lot") else 1
			y += STEP
		x += STEP
	t.check(bare == 0, "%s: %d points of it have no asphalt" % [at, bare])


## Where the tile grid of the floor of `piece` starts.
func _grid(piece: Dictionary) -> Vector2:
	var node: Node2D = piece["node"]
	return node.position - node.tile_offset


## The driveway is sidewalk with no curb on its road side; the sidewalk either side of it has one.
func _check_driveway(t: TestContext, at: String, lot: Dictionary, streets: Array) -> void:
	var street: Vector2 = lot["street"]
	var driveway: Rect2 = lot["driveway"]
	var side := Vector2(street.y, street.x).abs()
	for end: float in [-0.45, 0.0, 0.45]:
		var p := driveway.get_center() + side * end * Lots.across(driveway, street)
		var piece := District.piece_at(streets, p)
		t.check(
			not piece.is_empty() and piece["kind"] == "sidewalk",
			"%s: its driveway at %s is no sidewalk" % [at, p.round()],
		)
		t.check(
			not piece.is_empty() and not piece["node"].marks.get("edges", []).has(street),
			"%s: its driveway at %s has a curb to the road" % [at, p.round()],
		)
	for end: float in [-1.0, 1.0]:
		var p := driveway.get_center() + side * end * (Lots.across(driveway, street) * 0.5 + 6.0)
		var piece := District.piece_at(streets, p)
		t.check(
			not piece.is_empty() and piece["node"].marks.get("edges", []).has(street),
			"%s: the sidewalk beside its driveway at %s has no curb" % [at, p.round()],
		)


## A path on the baked map from the driveway's road end to the centre of every bay.
func _check_paths(t: TestContext, at: String, lot: Dictionary, bays: Array) -> void:
	var map := NavWorld.map_of(t.world.district)
	var driveway: Rect2 = lot["driveway"]
	var from: Vector2 = driveway.get_center() + lot["street"] * (Lots.SIDEWALK * 0.5 - 4.0)
	for bay: Dictionary in bays:
		var to: Vector2 = bay["center"]
		var way := NavBuilder.route(map, from, to)
		t.check(
			way.size() > 1 and way[0].distance_to(from) < ARRIVES
				and way[way.size() - 1].distance_to(to) < ARRIVES,
			"%s: no path to the %s bay at %s (%s)" % [at, bay["variant"], to.round(), way],
		)


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var lots := DistrictReads.get_lots(district)
	var streets := DistrictReads.get_district_street(district)
	var bays := DistrictReads.get_bays(district)
	var positions := lots.map(func(lot: Dictionary) -> String: return lot["position"])
	positions.sort()
	t.require(positions == ["a", "b", "c"], "premise: a lot of each position (%s)" % [positions])
	_check_civilians(t, lots)
	await t.seconds(0.5)
	var bounds := WorldGen.district_bounds(district)
	for lot: Dictionary in lots:
		var at := "the lot %s of block %d" % [lot["position"], lot["block"]]
		t.check(
			bounds.encloses(lot["rect"]) and bounds.encloses(lot["driveway"]),
			"%s is outside the district's bounds %s" % [at, bounds],
		)
		_check_floors(t, at, lot, streets)
		_check_driveway(t, at, lot, streets)
		_check_paths(t, at, lot, Lots.bays_of(bays, lot["block"]))
