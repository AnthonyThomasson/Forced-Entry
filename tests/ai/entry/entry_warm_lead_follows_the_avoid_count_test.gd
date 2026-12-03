extends GameTest
## The entry asks for a hold's body map `EntryApproach.warm_lead` before its reader, and that lead
## keeps the margin (`MARGIN` frames) over the frames the avoid map's bake takes to land
## (`NavBake.frames_for`, which follows the district's floor), on every floor a seed gives, with
## curbside parking (and, in the `_curbs_off` one, without): a lead fixed at 36 frames was 9 frames
## over a count of 27, 3 over 33 and under 37 (#297), and the reader beat the bake. A count under
## the base keeps the base lead.

const Approach := preload("res://scenes/ai/behavior/entry/entry_approach.gd")
## The frames of margin the lead was set with: its 36 less the base count of 22.
const MARGIN := 14
## The avoid bake's base count (frames): `rebake.md`, a floor of 18.2 million px squared.
const BASE_COUNT := 22
const SEEDS := 200


func describe() -> Dictionary:
	return {
		"name": "The entry's warm lead follows the avoid map's count",
		"description": "Over the floors of 200 district seeds with parking, the lead is at least "
			+ "the avoid bake's frames plus the margin, and the base lead where the count is the "
			+ "base's.",
		"tags": ["ai", "entry", "navigation", "district", "parking"],
		"timeout": 60.0,
	}


## Whether the floors are built with curbside parking (`..._curbs_off_test` overrides it).
func _curbs() -> bool:
	return true


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"worldgen.curbs", _curbs())


func run(t: TestContext) -> void:
	var fps := float(Engine.physics_ticks_per_second)
	var most := 0
	for district_seed in range(1, SEEDS + 1):
		var extent: Rect2 = DistrictLayout.compute(district_seed, "")["extent"]
		var site := NavSite.new(null, [], NavBuilder.AGENT_RADIUS, extent)
		var count := NavBake.frames_for(site, true)
		var lead := Approach.warm_lead(NavBake.avoid_frames_over(site))
		most = maxi(most, count)
		t.check(
			lead * fps >= count + MARGIN - 0.001,
			"seed %d: lead %.1f frames, bake %d" % [district_seed, lead * fps, count],
		)
		if count <= BASE_COUNT:
			t.expect_near(lead, Approach.WARM_LEAD, 0.0001, "seed %d: base lead" % district_seed)
	t.check(most > BASE_COUNT, "premise: a floor over the base count (%d)" % most)
