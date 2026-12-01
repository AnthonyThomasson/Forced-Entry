extends GameTest
## A finished parking lot stays walkable (#295): its fence and lamp posts are carved out of the
## baked nav map, and a path runs from the driveway's road end to every bay's centre round them.
## Seed 10's district has a lot with a fence and a lot with lamps on the same sides.

const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const SEED := 10
## A route ends within this of the bay's centre (px).
const ARRIVES := 8.0


func describe() -> Dictionary:
	return {
		"name": "A fenced or lamp-lit lot is carved on the nav map but every bay is reachable",
		"description": "Fence pieces and lot lamp posts are holes in the nav map; a path runs from "
			+ "the driveway to the centre of every bay of every lot.",
		"tags": ["worldgen", "district", "parking", "lot", "navigation", "fence", "streetlight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.declared_match({ "defenders": { "count": 0 }, "invaders": { "count": 0 } })


## A hole in the map stands at the middle of `rect`: its nearest floor is at least `least` away.
func _carved(t: TestContext, map: RID, what: String, rect: Rect2, least: float) -> void:
	var off := NavBuilder.snap(map, rect.get_center()).distance_to(rect.get_center())
	t.check(
		off >= least,
		"%s at %s is not carved (floor %.1f px off)" % [what, rect.get_center().round(), off],
	)


## The lamp posts and fence pieces of `lot` are holes in the map: how many were checked.
func _check_carved(t: TestContext, map: RID, at: String, lot: Dictionary) -> int:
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


## A path on the baked map from the driveway's road end to the centre of every bay of `lot`.
func _check_routes(t: TestContext, map: RID, at: String, lot: Dictionary, bays: Array) -> void:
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


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	await t.seconds(0.5)
	var map := NavWorld.map_of(district)
	if not t.require(NavBuilder.ready(map), "the nav map is baked"):
		return
	var bays := DistrictReads.get_bays(district)
	var finished := 0
	for lot: Dictionary in DistrictReads.get_lots(district):
		var at := "the lot %s of block %d" % [lot["position"], lot["block"]]
		finished += _check_carved(t, map, at, lot)
		_check_routes(t, map, at, lot, bays)
	t.require(finished >= 3, "premise: %d fences and lamps checked" % finished)
