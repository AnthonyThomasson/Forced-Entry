extends RefCounted
## What a finished parking lot keeps on the baked nav map (not a test itself):
## `const Reach := preload("res://tests/_worldgen/lot_reach_probe.gd")`. Its fence and lamp posts
## are carved out of the map and a path runs from the driveway's road end to every bay's centre. The
## shared check also requires at least 3 routed angled bays at both 45 and 60 degrees, which binds
## every district that uses it (seeds 4 and 10).

const Lots := preload("res://tests/_worldgen/lot_probe.gd")
## A route ends within this of the bay's centre (px).
const ARRIVES := 8.0


## A hole in the map stands at the middle of `rect`: its nearest floor is at least `least` away.
static func _carved(t: TestContext, map: RID, what: String, rect: Rect2, least: float) -> void:
	var off := NavBuilder.snap(map, rect.get_center()).distance_to(rect.get_center())
	t.check(
		off >= least,
		"%s at %s is not carved (floor %.1f px off)" % [what, rect.get_center().round(), off],
	)


## `lot`, as a failure names it.
static func _where(lot: Dictionary) -> String:
	return "the lot %s of block %d" % [lot["position"], lot["block"]]


## The lamp posts and fence pieces of `lot` are holes in the map: how many were checked.
static func _check_carved(t: TestContext, map: RID, at: String, lot: Dictionary) -> int:
	var district: Node2D = t.world.district
	var checked := 0
	for lamp: Dictionary in DistrictReads.get_lot_lamps(district):
		if lamp["block"] == lot["block"]:
			_carved(t, map, "%s: a lamp post" % at, Lots.footprint(lamp["node"]), 5.0)
			checked += 1
	var holder := district.get_node_or_null("Lot Fences")
	if lot["structure"] == "fence" and holder != null:
		for piece: Node2D in holder.get_children():
			if (lot["rect"] as Rect2).grow(0.5).encloses(Lots.footprint(piece)):
				_carved(t, map, "%s: a fence piece" % at, Lots.footprint(piece), 4.0)
				checked += 1
	return checked


## A path on the baked map from the driveway's road end to the centre of every bay of `lot`; each
## angled bay routed is counted in `angled`, by its angle.
static func _check_routes(
	t: TestContext, map: RID, lot: Dictionary, bays: Array, angled: Dictionary,
) -> void:
	var at := _where(lot)
	var in_reach := Lots.SIDEWALK * 0.5 - 4.0
	var from: Vector2 = (lot["driveway"] as Rect2).get_center() + lot["street"] * in_reach
	for bay: Dictionary in Lots.bays_of(bays, lot["block"]):
		var to: Vector2 = bay["center"]
		var way := NavBuilder.route(map, from, to)
		t.check(
			way.size() > 1 and way[0].distance_to(from) < ARRIVES
				and way[way.size() - 1].distance_to(to) < ARRIVES,
			"%s: no path to the %s bay at %s" % [at, bay["variant"], to.round()],
		)
		if bay["angle"] != 90:
			angled[bay["angle"]] = angled.get(bay["angle"], 0) + 1


## Wait for the nav map, then check every lot of the test world's district:
## `{ "<position> fence": true, "<position> lamps": true }` for each finished lot checked, or empty
## when the map never baked.
static func check_district(t: TestContext) -> Dictionary:
	var district: Node2D = t.world.district
	await t.seconds(0.5)
	var map := NavWorld.map_of(district)
	if not t.require(NavBuilder.ready(map), "the nav map is baked"):
		return {}
	var bays := DistrictReads.get_bays(district)
	var finished := 0
	var angled := {}
	var seen := {}
	for lot: Dictionary in DistrictReads.get_lots(district):
		var carved := _check_carved(t, map, _where(lot), lot)
		finished += carved
		if carved > 0:
			seen["%s %s" % [lot["position"], lot["structure"]]] = true
		_check_routes(t, map, lot, bays, angled)
	t.require(finished >= 3, "premise: %d fences and lamps checked" % finished)
	for angle: int in [45, 60]:
		t.require(
			angled.get(angle, 0) >= 3,
			"premise: %d bays at %d degrees routed (%s)" % [angled.get(angle, 0), angle, angled],
		)
	return seen
