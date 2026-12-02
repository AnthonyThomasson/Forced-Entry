extends GameTest
## With curbside parking off a district's floor is the one `NavBakeConfig.avoid_frames` and
## `avoid_area` were measured on: no bigger, so the avoid count is `avoid_frames` as it was
## (`avoid_count_follows_the_district_floor` for the floor with parking lanes).

const SEED := 7


func describe() -> Dictionary:
	return {
		"name": "A district without parking lanes keeps the avoid count",
		"description": "With worldgen.curbs off the district floor is no bigger than avoid_area "
			+ "and the avoid bake's count is avoid_frames.",
		"tags": ["navigation", "district", "bake", "parking"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)
	s.switch(&"worldgen.curbs", false)


func run(t: TestContext) -> void:
	await t.seconds(0.3)
	var site: NavSite = t.world.match_handle.nav.site
	var area := site.bounds.get_area()
	if not t.require(area > 0.0, "premise: a district floor (%.0f)" % area):
		return
	t.check(
		area <= NavBakeConfig.avoid_area,
		"the floor (%.0f) is no bigger than the measured one (%.0f)"
			% [area, NavBakeConfig.avoid_area],
	)
	t.check(
		NavBake.frames_for(site, true) == NavBakeConfig.avoid_frames,
		"its avoid count is avoid_frames (%d)" % NavBake.frames_for(site, true),
	)
