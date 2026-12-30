extends GameTest
## The avoid count follows the floor with curbside parking off as well (`NavBake.frames_for`,
## `avoid_count_follows_the_floor`): a floor no bigger than the one it was measured on
## (`NavBakeConfig.avoid_area`), as seed 11's (18.0 million px2), keeps `avoid_frames`, and a
## district floor over it (192 of 200 seeds are, up to 32.0 million) gets the count in proportion,
## as its thread is longer. The count is not held at `avoid_frames` for the districts without
## parking: a fixed 22 was under what the bigger of them needed, and what is held without parking
## is the layout (`district_curbs`'s digests), not a bake's count.
##
## Re-pinned for #343: seed 11, was 7, whose floor with 340 px roads is over `avoid_area`.

const SEED := 11
const SEEDS := 200


func describe() -> Dictionary:
	return {
		"name": "A district without parking lanes has the avoid count of its floor",
		"description": "With worldgen.curbs off seed 11's floor, under the measured one, has "
			+ "avoid_frames and every seed's floor the count in proportion to its area.",
		"tags": ["navigation", "district", "bake", "parking"],
		"timeout": 60.0,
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
		"seed 11's floor (%.0f) is no bigger than avoid_area (%.0f)"
			% [area, NavBakeConfig.avoid_area],
	)
	t.check(
		NavBake.frames_for(site, true) == NavBakeConfig.avoid_frames,
		"its avoid count is avoid_frames (%d)" % NavBake.frames_for(site, true),
	)
	var layout_extent: Rect2 = DistrictLayout.compute(SEED, "")["extent"]
	t.expect_near(layout_extent.get_area(), area, 1.0, "the layout's extent is the site's floor")
	_check_sweep(t)


## Every seed's floor, from its layout (parking off): the count is `avoid_frames` in proportion to
## the area over `avoid_area`, never fewer, and some floors are over it.
func _check_sweep(t: TestContext) -> void:
	var over := 0
	for district_seed in range(1, SEEDS + 1):
		var extent: Rect2 = DistrictLayout.compute(district_seed, "")["extent"]
		var site := NavSite.new(null, [], NavBuilder.AGENT_RADIUS, extent)
		var frames := NavBake.frames_for(site, true)
		var want := ceili(
			NavBakeConfig.avoid_frames
			* maxf(1.0, extent.get_area() / NavBakeConfig.avoid_area)
		)
		t.check(frames == want, "seed %d: %d frames, %d wanted" % [district_seed, frames, want])
		t.check(
			frames >= NavBakeConfig.avoid_frames,
			"seed %d: under the base count" % district_seed,
		)
		over += 1 if extent.get_area() > NavBakeConfig.avoid_area else 0
	t.check(over > 0, "premise: no floor over avoid_area in %d seeds" % SEEDS)
