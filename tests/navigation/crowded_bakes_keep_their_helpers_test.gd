extends GameTest
## A district bake that overlaps others is baked as fast as one alone (`domain-navigation`
## `baker.md`, "A big floor is baked in bands"). A floor over `NavBands.BAND_AREA` is baked in
## bands on the calling thread and a helper thread; a bake that crowded with others once had no
## helper (the game's baking threads were two in all), so it ran its bands one after another:
## about 240 ms against 120, which a landing frame counted for the 120 waited out, holding the
## frame (grenade_match_stress' worst frame, 41 to 58 ms against 37, once three bakes overlapped).
## Here `ASKED` district avoid maps, as many as may bake at once, are asked in one frame: each is
## baked by a thread of the pool, and each must have a helper beside it while they are all
## baking (`NavBands.helpers_now`), not only the first.

const ASKED := 3
const COUNT := 60
const FRAME_MS := 8
## Every bake in flight has this many helper threads (the spec's rule: one each).
const HELPERS_EACH := 1


func describe() -> Dictionary:
	return {
		"name": "Crowded district bakes each keep a helper thread",
		"description": "Three district avoid maps asked in one frame: while all three are "
			+ "baking, each has a helper thread for its bands,.",
		"tags": ["navigation", "bake", "avoid", "district", "bands"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(7)
	s.switch(&"nav.rebake", false)
	s.set_static(NavBakeConfig, &"avoid_frames", COUNT)
	s.set_static(NavBakeConfig, &"at_once", ASKED)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav := NavWorld.on(NavWorld.map_of(t.world))
	if not t.require(nav != null, "the planning region is found from the world's map"):
		return
	var at := (t.rooms[0]["rect"] as Rect2).get_center()
	var maps: Array[RID] = []
	for i in ASKED:
		var corner := at + Vector2(i * 12, 0)
		var hole := PackedVector2Array([
			corner, corner + Vector2(8, 0), corner + Vector2(8, 8), corner + Vector2(0, 8),
		])
		maps.append(NavBuilder.avoid_map(nav.region, "crowd%d" % i, [hole]))
	var most := 0
	for _frame in COUNT * 2:
		most = maxi(most, NavBands.helpers_now())
		OS.delay_msec(FRAME_MS)
		await t.frames(1)
		if maps.all(func(m: RID) -> bool: return NavBuilder.ready(m)):
			break
	t.check(
		maps.all(func(m: RID) -> bool: return NavBuilder.ready(m)),
		"every one of the %d maps landed and answers" % ASKED,
	)
	t.expect_eq(
		most, ASKED * HELPERS_EACH, "helper threads at work while %d bakes crowded" % ASKED,
	)
