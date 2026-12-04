extends GameTest
## What a parking lot keeps clear (#295, #296): its aisle and driveway take a van with room to
## spare, an angled bay's mouth leaves its aisle clear along the bay's axis for a car's length, the
## driveway crosses the whole sidewalk from the aisle to the street the lot borders, the lot lies in
## its block off the tower and its podium, nothing solid stands in a bay, the aisle or the driveway,
## no street lamp, clutter or podium stands anywhere in the lot, and no lamp or clutter in the
## driveway's mouth. Read through `DistrictReads`, `WorldGen.get_streetlights` / `get_clutter` and
## the pieces of the district.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const PlanProbe := preload("res://tests/_general/plan_probe.gd")
const SEEDS := 12
## The least width of an aisle and a driveway (px): a van's (125) and a margin.
const LEAST_WIDTH := 150.0
## A car's length (px): the room from an angled bay's mouth, along its axis, before the aisle's far
## edge, for a car backing out.
const BACK_OUT := 220.0
## The least a mouth reaches past its driveway on either side (px).
const MOUTH_PAST := 16.0
## A tower's body past its rooms: half its wall (6), the podium band (20) and the margin (10).
const TOWER_BODY := 36.0


func describe() -> Dictionary:
	return {
		"name": "A parking lot, its aisle, driveway and mouth are kept clear",
		"description": "Aisle and driveway take a van; the driveway runs from the aisle to the "
			+ "street; nothing solid stands in a lot's ways, nor lamp or clutter in its mouth.",
		"tags": ["worldgen", "district", "parking", "lot", "driveway", "streetlight", "clutter"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


## The aisle and driveway are wide enough, and the driveway runs the sidewalk's whole depth from
## the aisle to the street.
func _check_ways(t: TestContext, at: String, lot: Dictionary, streets: Array) -> void:
	var street: Vector2 = lot["street"]
	var aisle: Rect2 = lot["aisle"]
	var driveway: Rect2 = lot["driveway"]
	var rect: Rect2 = lot["rect"]
	# An aisle runs along the street, or into the block (`b`).
	var runs := street if lot["position"] == "b" else Vector2(street.y, street.x).abs()
	t.check(
		Lots.across(aisle, runs) >= LEAST_WIDTH,
		"%s: the aisle is %.0f px wide" % [at, Lots.across(aisle, runs)],
	)
	t.check(
		Lots.across(driveway, street) >= LEAST_WIDTH,
		"%s: the driveway is %.0f px wide" % [at, Lots.across(driveway, street)],
	)
	t.check(
		is_equal_approx(Lots.along(driveway, street), Lots.SIDEWALK),
		"%s: the driveway %s is not the sidewalk's depth" % [at, driveway],
	)
	# One step in from the driveway is the aisle, one step out the street's asphalt.
	var middle := driveway.get_center()
	var reach := Lots.SIDEWALK * 0.5 + 6.0
	for end: float in [-0.5, 0.0, 0.5]:
		var from := middle + Vector2(street.y, street.x).abs() * end * (LEAST_WIDTH - 4.0)
		t.check(
			aisle.has_point(from - street * reach),
			"%s: the driveway at %s does not meet the aisle %s" % [at, from, aisle],
		)
		t.check(
			District.covered(streets, from + street * reach, "street"),
			"%s: the driveway at %s leads to no street" % [at, from],
		)
	t.check(rect.encloses(aisle.grow(-0.5)), "%s: its aisle leaves the lot" % at)


## The mouth holds the driveway and a margin either side of it.
func _check_mouth(t: TestContext, at: String, lot: Dictionary) -> void:
	var street: Vector2 = lot["street"]
	var wide := Vector2(street.y, street.x).abs() * MOUTH_PAST
	var driveway: Rect2 = lot["driveway"]
	t.check(
		(lot["mouth"] as Rect2).grow(0.5).encloses(driveway.grow_individual(
			wide.x, wide.y, wide.x, wide.y,
		)),
		"%s: the mouth %s has no margin round %s" % [at, lot["mouth"], driveway],
	)


## The lot lies in its block's tower area, off every tower's body.
func _check_in_block(
	t: TestContext,
	at: String,
	lot: Dictionary,
	streets: Array,
	towers: Array,
) -> void:
	var rect: Rect2 = lot["rect"]
	var area := Lots.pavement(streets, lot["block"]).grow(-Lots.SIDEWALK)
	t.check(area.grow(0.5).encloses(rect), "%s: %s is not in its block %s" % [at, rect, area])
	for tower: Dictionary in towers:
		t.check(
			not Lots.meet(rect, (tower["rect"] as Rect2).grow(TOWER_BODY)),
			"%s lies against the tower of block %d" % [at, tower["block"]],
		)


## Nothing solid in the bays (their painted parallelograms), the aisle or the driveway.
func _check_solids(t: TestContext, at: String, lot: Dictionary, bays: Array, solids: Array) -> void:
	var ways: Array = [lot["aisle"], lot["driveway"]]
	for piece: Node2D in solids:
		var stands := Lots.footprint(piece)
		for way: Rect2 in ways:
			if not t.check(
				not Lots.meet(stands, way),
				"%s: %s stands at %s, in %s" % [at, piece.name, stands, way],
			):
				return
		for bay: Dictionary in bays:
			if not t.check(
				not Lots.in_bay(stands, bay),
				"%s: %s stands at %s, in the bay %s" % [at, piece.name, stands, bay["corners"]],
			):
				return


## The aisle is as wide as an angled bay's way out needs and clear along it: from each angled bay's
## mouth, a car's length along the bay's axis stays inside the lot, off every bay, clear of anything
## solid, and ends in the aisle (P26). How many angled bays were checked.
func _check_way_out(
	t: TestContext,
	at: String,
	lot: Dictionary,
	bays: Array,
	solids: Array,
) -> int:
	var checked := 0
	var feet: Array = solids.map(func(piece: Node2D) -> Rect2: return Lots.footprint(piece))
	for bay: Dictionary in bays:
		if bay["angle"] == 90:
			continue
		checked += 1
		var shape := Lots.shape(bay)
		var from: Vector2 = shape["mouth"]
		var one := "%s: the %s bay at %s" % [at, bay["variant"], from.round()]
		for step in range(1, int(BACK_OUT / 4.0) + 1):
			var point: Vector2 = from + shape["axis"] * 4.0 * step
			var blocked := _blocking(point, lot, bays, feet)
			t.check(blocked == "", "%s: %.0f px out %s" % [one, 4.0 * step, blocked])
		t.check(
			(lot["aisle"] as Rect2).grow(0.5).has_point(from + shape["axis"] * BACK_OUT),
			"%s: the aisle %s ends before a car's length" % [one, lot["aisle"]],
		)
	return checked


## What stops a car at `point` on a bay's way out, or "": the lot's edge, a bay or a solid.
func _blocking(point: Vector2, lot: Dictionary, bays: Array, feet: Array) -> String:
	if not (lot["rect"] as Rect2).grow(0.5).has_point(point):
		return "leaves the lot"
	for bay: Dictionary in bays:
		if Geometry2D.is_point_in_polygon(point, bay["corners"]):
			return "is in a bay"
	for stands: Rect2 in feet:
		if stands.has_point(point):
			return "is under a solid at %s" % stands
	return ""


## No street lamp, clutter or podium anywhere in the lot, and none in its driveway's mouth.
func _check_street_pieces(
	t: TestContext,
	at: String,
	lot: Dictionary,
	pieces: Array,
) -> void:
	for piece: Array in pieces:
		var stands: Rect2 = piece[1]
		for key: String in ["rect", "driveway", "mouth"]:
			t.check(
				not Lots.meet(stands, lot[key]),
				"%s: the %s at %s is in its %s" % [at, piece[0], stands, key],
			)


## `[what, footprint]` of every street lamp's post, clutter piece and podium segment.
func _street_pieces(district: Node2D) -> Array:
	var out: Array = []
	for lamp: Dictionary in WorldGen.get_streetlights(district):
		out.append(["lamp", Lots.footprint(lamp["node"])])
	for piece: Dictionary in WorldGen.get_clutter(district):
		out.append([piece["key"], Lots.footprint(piece["node"])])
	for tower: Dictionary in DistrictReads.get_towers(district):
		for piece: Node2D in tower["podium"]:
			out.append(["podium", Lots.footprint(piece)])
	return out


func run(t: TestContext) -> void:
	var checked := 0
	var angled := 0
	for district_seed in range(1, SEEDS + 1):
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		var streets := DistrictReads.get_district_street(district)
		var towers := DistrictReads.get_towers(district)
		var bays := DistrictReads.get_bays(district)
		var pieces := _street_pieces(district)
		var solids := PlanProbe.pieces_under(district).filter(
			func(piece: Node2D) -> bool: return piece.get("solid"),
		)
		t.require(solids.size() > 100, "premise: seed %d has solid pieces" % district_seed)
		for lot: Dictionary in DistrictReads.get_lots(district):
			var at := "seed %d: the lot of block %d" % [district_seed, lot["block"]]
			_check_ways(t, at, lot, streets)
			_check_mouth(t, at, lot)
			_check_in_block(t, at, lot, streets, towers)
			var own := Lots.bays_of(bays, lot["block"])
			_check_solids(t, at, lot, own, solids)
			angled += _check_way_out(t, at, lot, own, solids)
			_check_street_pieces(t, at, lot, pieces)
			checked += 1
		district.queue_free()
		await t.frames(2)
	t.require(checked >= SEEDS * 2, "premise: %d lots checked" % checked)
	t.require(angled >= 20, "premise: %d angled bays checked" % angled)
