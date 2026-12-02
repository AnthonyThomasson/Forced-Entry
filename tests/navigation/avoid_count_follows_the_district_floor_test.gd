extends GameTest
## A district's avoid maps land `NavBake.frames_for` frames after their start, a count that follows
## the floor's area (`avoid_count_follows_the_floor`): with curbside parking on, the roads are wider
## and the floor is bigger than the one `NavBakeConfig.avoid_frames` was measured on, so the count
## is longer (the bake's thread is: 17 frames of a 5v5 match's median against 13 to 14, 11 of 38
## late against 7 of 40, and the grenade guard's one late avoid bake held a frame 55 ms: #297).
## With curbs off the floor is the measured one and the count is `avoid_frames` as it was.

const SEED := 7


func describe() -> Dictionary:
	return {
		"name": "A district's avoid maps' count follows its floor",
		"description": "With curbside parking on the avoid bake's count is over avoid_frames, in "
			+ "proportion to the floor's area; with it off it is avoid_frames.",
		"tags": ["navigation", "district", "bake", "parking"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.seconds(0.3)
	var site: NavSite = t.world.match_handle.nav.site
	var area := site.bounds.get_area()
	var frames := NavBake.frames_for(site, true)
	if not t.require(area > 0.0, "premise: a district floor (%.0f)" % area):
		return
	t.check(
		area > NavBakeConfig.avoid_area,
		"the floor with parking lanes (%.0f) is bigger than the measured one (%.0f)"
			% [area, NavBakeConfig.avoid_area],
	)
	t.check(
		frames == ceili(NavBakeConfig.avoid_frames * area / NavBakeConfig.avoid_area)
			and frames > NavBakeConfig.avoid_frames,
		"its avoid count follows the area: %d against %d" % [frames, NavBakeConfig.avoid_frames],
	)
	t.check(
		NavBake.frames_for(site) == NavBakeConfig.district_frames,
		"the planning bake's count is as it was",
	)
