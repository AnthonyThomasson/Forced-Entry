extends GameTest
## A district's planning bake of a floor of four bands (`NavBands`) is baked a thread to a band
## (`domain-navigation`, `baker.md`, "A big floor is baked in bands"), as far as the machine's
## processors allow: its threads are at most a third of them, and two at least. From 12 processors
## up all four bands are baked at once, so it takes its longest band and the weld, not two bands one
## after another. Its mesh is the one a single thread makes of the same bands.

const SEED := 7
## A floor over three bands of 6 million px squared is cut into four, the most.
const THREE_BANDS := 18.0e6
const FOUR := 4


func describe() -> Dictionary:
	return {
		"name": "A district's planning bake runs a thread to a band",
		"description": "A district's planning bake of four bands bakes a band on each of its "
			+ "threads at once (all four on 12 processors or more), and its mesh is the one a "
			+ "single thread makes.",
		"tags": ["navigation", "bake", "district", "bands"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var district: Node2D = t.world.district
	var area := WorldGen.district_bounds(district).get_area()
	if not t.require(area > THREE_BANDS, "premise: a floor of four bands (%.0f px2)" % area):
		return
	var nav: NavWorld = t.world.match_handle.nav
	var job := NavSource.job(nav.site, NavBuilder.furniture_holes(district))
	StaticLedger.override(NavBands, &"most_at_once", 0)  # the world's own bake counted
	var together := _mesh(NavSource.bake(job, district.position))
	t.expect_eq(NavBands.most_at_once, _threads(), "bands baked at once")
	StaticLedger.override(NavBakeConfig, &"planning_band_helpers", 0)
	StaticLedger.override(NavBands, &"most_at_once", 0)
	var alone := _mesh(NavSource.bake(job, district.position))
	t.expect_eq(NavBands.most_at_once, 1, "premise: with no helper one thread bakes them all")
	t.check(not alone[1].is_empty(), "premise: the bake made polygons")
	t.check(
		together == alone,
		"the same mesh (%d and %d vertices, %d and %d polygons)"
			% [together[0].size(), alone[0].size(), together[1].size(), alone[1].size()],
	)


## The threads a bake of four bands has on this machine: a third of its processors, 2 to 4.
func _threads() -> int:
	return clampi(floori(OS.get_processor_count() / 3.0), 2, FOUR)


## `poly`'s mesh as `[vertices, polygons]`, copied: the next bake into `poly` clears it.
func _mesh(poly: NavigationPolygon) -> Array:
	var polygons: Array = []
	for i in poly.get_polygon_count():
		polygons.append(poly.get_polygon(i))
	return [poly.vertices.duplicate(), polygons]
