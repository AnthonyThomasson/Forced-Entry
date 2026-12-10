extends GameTest
## Every district avoid bake is baked in two threads, however many are baking (`domain-navigation`
## `baker.md`, "A big floor is baked in bands"): a floor over `NavBands.BAND_AREA` is cut into
## bands, and the bake's own thread and its helper (`NavBakeConfig.band_helpers`) each take one at
## a time. Here as many district avoid maps as may bake at once (`width`) are asked in one frame,
## and while they bake the most bands being baked at once (`NavBands.most_at_once`, counted
## around each band's bake on whichever thread takes it) is two for each: `2 * width`. A bake that
## ran its bands one after another, or a helper that took none, would show `width`.
## `width` is the pool's share of its threads for normal-priority tasks, as in
## `crowded_bakes_are_not_late` (3 on a machine of 10 threads or more, fewer on a smaller one:
## the pool runs no more bakes at once than that). With a width of 1 (a machine under 7 threads)
## the test shows that a bake has its helper and cannot tell a helper shared between bakes from
## one each: that needs two bakes to overlap.

const COUNT := 60
const FRAME_MS := 8
## The pool's share of its threads for normal-priority tasks (the project's default).
const POOL_SHARE := 0.3
## Threads that bake one district floor: the bake's own and its helper.
const THREADS_EACH := 2


func describe() -> Dictionary:
	return {
		"name": "Crowded district avoid bakes are each baked in two threads",
		"description": "As many district avoid maps as the pool bakes at once, asked in one "
			+ "frame: while they bake, two bands for each are being baked at once.",
		"tags": ["navigation", "bake", "avoid", "district", "bands"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(7)
	s.switch(&"nav.rebake", false)
	s.set_static(NavBakeConfig, &"avoid_frames", COUNT)
	s.set_static(NavBakeConfig, &"at_once", _width())


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav := NavWorld.on(NavWorld.map_of(t.world))
	if not t.require(nav != null, "the planning region is found from the world's map"):
		return
	var width := _width()
	var at := (t.rooms[0]["rect"] as Rect2).get_center()
	var maps: Array[RID] = []
	StaticLedger.override(NavBands, &"most_at_once", 0)  # the world's own bakes counted
	for i in width:
		var corner := at + Vector2(i * 12, 0)
		var hole := PackedVector2Array([
			corner, corner + Vector2(8, 0), corner + Vector2(8, 8), corner + Vector2(0, 8),
		])
		maps.append(NavBuilder.avoid_map(nav.region, "crowd%d" % i, [hole]))
	for _frame in COUNT * 2:
		OS.delay_msec(FRAME_MS)
		await t.frames(1)
		if maps.all(func(m: RID) -> bool: return NavBuilder.ready(m)):
			break
	t.check(
		maps.all(func(m: RID) -> bool: return NavBuilder.ready(m)),
		"every one of the %d maps landed and answers" % width,
	)
	t.expect_eq(
		NavBands.most_at_once,
		width * THREADS_EACH,
		"bands baked at once while %d district bakes crowded" % width,
	)


## The bakes the pool runs at once: its share of the machine's threads, 1 to the game's 3.
func _width() -> int:
	return clampi(int(OS.get_processor_count() * POOL_SHARE), 1, 3)
