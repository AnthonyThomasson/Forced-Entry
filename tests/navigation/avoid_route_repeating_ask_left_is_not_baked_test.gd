extends GameTest
## `NavBuilder.avoid_route`'s `repeats` reaches the bake (interface 9, issue #276): with one bake at
## a time, a held route asked once by a repeating asker is dropped when its turn comes, while one
## asked once by a plain asker is baked in its turn.

const ARENA := Rect2(0, 0, 900, 500)
const FROM := Vector2(100, 250)
const TO := Vector2(800, 250)
const WAIT := 12


func describe() -> Dictionary:
	return {
		"name": "A repeating avoid route nobody asks for again is not baked",
		"description": "Of two held avoid routes asked once, the repeating asker's is never "
			+ "baked and the plain asker's is.",
		"tags": ["navigation", "bake", "avoid"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(ARENA)
	s.switch(&"nav.rebake", false)
	s.set_static(NavBakeConfig, &"at_once", 1)
	s.set_static(NavBakeConfig, &"house_frames", WAIT)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var map := NavWorld.map_of(t.world)
	var started := NavBake.started_total
	NavBuilder.avoid_route(map, _carve("first"), FROM, TO)
	NavBuilder.avoid_route(map, _carve("left"), FROM, TO, true)
	NavBuilder.avoid_route(map, _carve("once"), FROM, TO)
	await t.frames(WAIT * 4)
	t.expect_eq(NavBake.started_total - started, 2, "the first and the plain asker's were baked")
	t.check(
		NavBuilder.avoid_route(map, _carve("once"), FROM, TO).has("path"),
		"the plain asker's route is answered",
	)
	t.expect_eq(
		NavBuilder.avoid_route(map, _carve("left"), FROM, TO, true),
		{ "pending": true },
		"the one left is still pending, and this ask bakes it",
	)
	var ask := func() -> Dictionary:
		return NavBuilder.avoid_route(map, _carve("left"), FROM, TO, true)
	t.check(
		await t.until(func(): return ask.call().has("path"), 3.0),
		"asked every frame, it is answered",
	)


## The carve named `key`: a wall of floor across the middle.
func _carve(key: String) -> Dictionary:
	var wall := PackedVector2Array([
		Vector2(400, 100), Vector2(440, 100), Vector2(440, 400), Vector2(400, 400),
	])
	return { "key": key, "holes": [wall] }
