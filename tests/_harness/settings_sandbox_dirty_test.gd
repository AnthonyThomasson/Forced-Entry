extends GameTest
## Harness self-test: the reset itself, not `restore()`. `run` leaves Settings dirty, as a test or a
## Main before it would (Debug off, a setup, overlays and overlay scopes filled, another path),
## builds a second world on it and finds every static at its declared default and `path` on the
## scratch file, judged by reflection (`SettingsSandboxProbe`), no field named. Without
## `_reset_settings` that world builds on the dirt and this goes red.
##
## It dirties inside `run`, through the `StaticLedger`, which puts the dirt away when the test ends.

const SettingsSandboxProbe := preload("res://tests/_harness/settings_sandbox_probe.gd")
const TestWorld := preload("res://scenes/testing/test_world.gd")


func describe() -> Dictionary:
	return {
		"name": "A world built on dirty Settings resets every static",
		"tags": ["harness", "statics", "settings"],
		"internal": true,
		"timeout": 8.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	await t.frames(2)
	# A path no test or save reads: the dirt must never reach the live settings file.
	StaticLedger.override(Settings, &"path", "user://test_scratch/settings_dirty_harness.json")
	StaticLedger.override(Settings, &"debug", false)
	StaticLedger.override(Settings, &"setup", { "side": "invaders", "seed": 5 })
	StaticLedger.override(Settings, &"overlays", { "show_dirty": true })
	StaticLedger.override(Settings, &"overlay_scopes", { "play": "defenders" })
	# Far from this test's own arena: two worlds share the physics space.
	var world := TestWorld.new()
	world.name = "TestWorldOnDirt"
	t.world.get_parent().add_child(world)
	await world.build(TestSetup.new().arena(Rect2(4000, 4000, 120, 120)))
	# No early return from here: the second world is put away below either way.
	SettingsSandboxProbe.check_defaults(t)
	t.check(Settings.debug, "Debug is back on")
	world.restore()
	world.queue_free()
	await t.frames(2)
