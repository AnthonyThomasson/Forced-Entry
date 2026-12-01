extends GameTest
## A planning re-bake's result is taken in on a fixed physics frame, `NavBakeConfig.house_frames`
## after it started, not whenever its worker thread finishes: until that frame the region holds the
## previous polygon, on it the new one is assigned and `done` called, every time. The same count
## whatever the thread's wall-clock is what makes a match play the same fight on every run.


func describe() -> Dictionary:
	return {
		"name": "A re-bake lands on its fixed frame",
		"description": "rebake_now leaves the region's polygon alone until the physics frame "
			+ "house_frames after it started, then assigns it and calls back, three times over.",
		"tags": ["navigation", "bake", "rebake"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 300))
	s.switch(&"nav.rebake", false)
	s.object(&"shelf", "bookshelf", Vector2(300, 150))


func run(t: TestContext) -> void:
	await t.seconds(0.5)  # the first bake is applied a frame or two after the build
	var nav: NavWorld = t.world.match_handle.nav
	var region := nav.region
	for attempt in 3:
		var before := NavPlan.polygon_of(region)
		var started := Engine.get_physics_frames()
		var landed_at := [-1]  # a lambda captures an int by value
		nav.rebake_now(func() -> void: landed_at[0] = Engine.get_physics_frames())
		var early := false
		for i in NavBakeConfig.house_frames * 2:
			if landed_at[0] >= 0:
				break
			early = early or NavPlan.polygon_of(region) != before
			await t.frames(1)
		t.check(
			not early,
			"attempt %d: the region keeps its polygon until the bake lands" % attempt,
		)
		if not t.require(landed_at[0] >= 0, "attempt %d: the bake lands and calls back" % attempt):
			return
		t.check(
			landed_at[0] - started == NavBakeConfig.house_frames,
			"attempt %d: it lands %d physics frames after it started (%d)"
				% [attempt, NavBakeConfig.house_frames, landed_at[0] - started],
		)
		t.check(
			NavPlan.polygon_of(region) != before,
			"attempt %d: the region holds the new polygon once it has landed" % attempt,
		)
