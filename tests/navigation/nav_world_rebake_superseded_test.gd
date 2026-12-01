extends GameTest
## Interface 9: a planning bake still in flight when `NavWorld.rebake_now` starts another is
## superseded. It lands first, and the re-baker is still busy then: only the later bake's landing
## says what the maps hold. Each caller's `done` is called all the same.


func describe() -> Dictionary:
	return {
		"name": "A superseded planning bake leaves the re-baker busy",
		"description": "Two forced re-bakes in one frame: both call done, and the re-baker is "
			+ "busy until the second has landed.",
		"tags": ["navigation", "bake", "rebake"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 300))
	s.switch(&"nav.rebake", false)
	s.object(&"shelf", "bookshelf", Vector2(300, 150))


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav: NavWorld = t.world.match_handle.nav
	# Whether the re-baker was busy as each caller's `done` was called.
	var busy := {}
	nav.rebake_now(func() -> void: busy["first"] = nav.updater.busy())
	nav.rebake_now(func() -> void: busy["second"] = nav.updater.busy())
	if not t.require(
		await t.until(func() -> bool: return busy.size() == 2, 5.0),
		"both callers are told their bake landed",
	):
		return
	t.check(busy["first"], "busy still when the superseded bake lands")
	t.check(not busy["second"], "and not once the later one has")
