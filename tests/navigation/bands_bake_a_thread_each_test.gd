extends GameTest
## A district's planning bake of a floor of four bands (`NavBands`) is baked a thread to a band
## (`domain-navigation`, `baker.md`, "A big floor is baked in bands"), so it takes its longest band
## and the weld, not two bands one after another, and its mesh is the one a single thread makes of
## the same bands.

const SEED := 7
## A floor over three bands of 6 million px squared is cut into four, the most.
const THREE_BANDS := 18.0e6
const FOUR := 4


func describe() -> Dictionary:
	return {
		"name": "A district's planning bake runs a thread to a band",
		"description": "A district's planning bake of four bands bakes all four at once, and its "
			+ "mesh is the one a single thread makes.",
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
	NavBands.most_at_once = 0
	var together := _mesh(NavSource.bake(job, district.position))
	t.expect_eq(NavBands.most_at_once, FOUR, "bands baked at once")
	var helpers := NavBakeConfig.planning_band_helpers
	NavBakeConfig.planning_band_helpers = 0
	NavBands.most_at_once = 0
	var alone := _mesh(NavSource.bake(job, district.position))
	NavBakeConfig.planning_band_helpers = helpers
	t.expect_eq(NavBands.most_at_once, 1, "premise: with no helper one thread bakes them all")
	t.check(not alone[1].is_empty(), "premise: the bake made polygons")
	t.check(
		together == alone,
		"the same mesh (%d and %d vertices, %d and %d polygons)"
			% [together[0].size(), alone[0].size(), together[1].size(), alone[1].size()],
	)


## `poly`'s mesh as `[vertices, polygons]`, copied: the next bake into `poly` clears it.
func _mesh(poly: NavigationPolygon) -> Array:
	var polygons: Array = []
	for i in poly.get_polygon_count():
		polygons.append(poly.get_polygon(i))
	return [poly.vertices.duplicate(), polygons]
