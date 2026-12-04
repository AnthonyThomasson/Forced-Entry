extends GameTest
## What finishes a parking lot (#295): a fenced lot's fence runs are stood as solid `lot_fence`
## pieces inside the lot, a lit lot has one or two lamp posts on its back edge, apart from the
## street lamps (`get_lot_lamps`, never `get_streetlights`); none of them stands in a bay, the
## aisle, the driveway or its mouth, and an open lot has neither. Read through `DistrictReads` and
## the pieces of the district.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const PlanProbe := preload("res://tests/_general/plan_probe.gd")
## Seeds 1 to this: between them a lot of every position and structure.
const SEEDS := 16
## A fence piece is this deep (px), the fence depth the layout draws its runs by.
const FENCE_DEEP := 10.0


func describe() -> Dictionary:
	return {
		"name": "A lot's fence and lamps stand on its edge, off its bays, aisle and driveway",
		"description": "A fenced lot has solid lot_fence pieces along its runs, a lit lot one or "
			+ "two posts in its back band (not among the street lamps), an open one neither; none "
			+ "stands in a bay, the aisle, the driveway or its mouth.",
		"tags": ["worldgen", "district", "parking", "lot", "streetlight", "fence", "anchored"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


## The pieces `holder_name` of `district` holds, or none.
func _pieces_in(district: Node2D, holder_name: String) -> Array:
	var holder := district.get_node_or_null(holder_name)
	return [] if holder == null else PlanProbe.pieces_under(holder)


## The fence pieces of the lot: those standing in its rect.
func _fence_of(lot: Dictionary, fences: Array) -> Array:
	return fences.filter(
		func(piece: Node2D) -> bool:
			return (lot["rect"] as Rect2).grow(0.5).encloses(Lots.footprint(piece)),
	)


## No fence piece or lamp post of the lot stands in a bay (its painted parallelogram, straight or
## angled), the aisle, the driveway or the mouth.
func _check_off_ways(
	t: TestContext,
	at: String,
	lot: Dictionary,
	bays: Array,
	pieces: Array,
) -> void:
	var ways: Array = [lot["aisle"], lot["driveway"], lot["mouth"]]
	for piece: Array in pieces:
		for way: Rect2 in ways:
			if not t.check(
				not Lots.meet(piece[1], way),
				"%s: the %s at %s is in %s" % [at, piece[0], piece[1], way],
			):
				return
		for bay: Dictionary in bays:
			if not t.check(
				not Lots.in_bay(piece[1], bay),
				"%s: the %s at %s is in the bay %s" % [at, piece[0], piece[1], bay["corners"]],
			):
				return


## A fenced lot's fence stands along each run, solid and 10 px deep, and nothing else of the lot's
## stands as a fence.
func _check_fence(t: TestContext, at: String, lot: Dictionary, fence: Array) -> void:
	var runs: Array = lot["fence"]
	t.check(
		fence.is_empty() != (lot["structure"] == "fence"),
		"%s: %d fence pieces" % [at, fence.size()],
	)
	for stretch: Rect2 in runs:
		var length := 0.0
		for piece: Node2D in fence:
			var stands := Lots.footprint(piece)
			t.check(piece.get("solid") and piece.get("anchored"), "%s: a fence piece is solid" % at)
			t.expect_near(
				minf(
					stands.size.x,
					stands.size.y,
				), FENCE_DEEP, 0.1, "%s: a fence piece's depth" % at
			)
			if stretch.grow(0.5).encloses(stands):
				length += maxf(stands.size.x, stands.size.y)
		var whole := maxf(stretch.size.x, stretch.size.y)
		t.check(
			length >= whole - 16.0 and length <= whole + 0.5,
			"%s: the run %s holds %.0f px of fence" % [at, stretch, length],
		)


## A lit lot's one or two posts stand in its back band, the street lamps hold none of them, and the
## lot's record is its own.
func _check_lamps(
	t: TestContext,
	at: String,
	lot: Dictionary,
	lot_lamps: Array,
	lamps: Array,
) -> void:
	var mine := lot_lamps.filter(
		func(lamp: Dictionary) -> bool: return lamp["block"] == lot["block"],
	)
	t.check(
		lot["lamps"].size() == mine.size(),
		"%s: the record holds %d lamps" % [at, lot["lamps"].size()],
	)
	for record: Dictionary in lot["lamps"]:
		t.check(
			mine.any(func(lamp: Dictionary) -> bool: return lamp["pos"] == record["pos"]),
			"%s: the record's lamp at %s has no post" % [at, record["pos"]],
		)
	if lot["structure"] != "lamps":
		t.check(mine.is_empty(), "%s: %d lamps in an unlit lot" % [at, mine.size()])
		return
	t.check(mine.size() in [1, 2], "%s: %d lamp posts" % [at, mine.size()])
	for lamp: Dictionary in mine:
		var post := Lots.footprint(lamp["node"])
		t.check(
			(lot["lamp_edge"] as Rect2).grow(0.5).encloses(post),
			"%s: the post at %s is off the band %s" % [at, post, lot["lamp_edge"]],
		)
		t.check(not lamps.any(
			func(street_lamp: Dictionary) -> bool: return street_lamp["node"] == lamp["node"]
		), "%s: a lot lamp is among the street lamps" % at)


## What the sweep names a lot by: its position and structure, or just "open".
func _kind(lot: Dictionary) -> String:
	if lot["structure"] == "open":
		return "open"
	return "%s %s" % [lot["position"], lot["structure"]]


func run(t: TestContext) -> void:
	var seen := {}
	for district_seed in range(1, SEEDS + 1):
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		var bays := DistrictReads.get_bays(district)
		var fences := _pieces_in(district, "Lot Fences")
		var lot_lamps := DistrictReads.get_lot_lamps(district)
		var lamps := WorldGen.get_streetlights(district)
		for lot: Dictionary in DistrictReads.get_lots(district):
			var at := "seed %d: the lot of block %d" % [district_seed, lot["block"]]
			var mine := _fence_of(lot, fences)
			var pieces: Array = mine.map(
				func(piece: Node2D) -> Array: return ["fence piece", Lots.footprint(piece)],
			)
			for lamp: Dictionary in lot_lamps:
				if lamp["block"] == lot["block"]:
					pieces.append(["lamp post", Lots.footprint(lamp["node"])])
			_check_off_ways(t, at, lot, Lots.bays_of(bays, lot["block"]), pieces)
			_check_fence(t, at, lot, mine)
			_check_lamps(t, at, lot, lot_lamps, lamps)
			seen[_kind(lot)] = true
			if lot["angle"] != 90:
				seen["angled %s" % lot["structure"]] = true
		district.queue_free()
		await t.frames(2)
	for wanted in [
		"a fence", "b fence", "c fence", "a lamps", "b lamps", "c lamps", "open", "angled fence",
		"angled lamps",
	]:
		t.check(seen.has(wanted), "premise: the sweep has a lot '%s' (%s)" % [wanted, seen.keys()])
