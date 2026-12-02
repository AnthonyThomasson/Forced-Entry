extends GameTest
## Harness self-test: the reset itself, not `restore()`. `configure` leaves Settings dirty by plain
## assignment, as a test or a Main before it would (Debug off, a setup, overlays and overlay scopes
## filled, another path); `run` finds every static at its declared default and `path` on the scratch
## file, judged by reflection (`SettingsSandboxProbe`), no field named. Without `_reset_settings`
## the world builds on the dirt and this goes red. The dirt is in memory only: every test after
## this one is reset too, and `restore()` hands the dirt back to the process, never to a test.

const SettingsSandboxProbe := preload("res://tests/_harness/settings_sandbox_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A world built on dirty Settings resets every static",
		"tags": ["harness", "statics", "settings"],
		"internal": true,
		"timeout": 3.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	# A path no test or save reads: the dirt must never reach the live settings file.
	Settings.path = "user://test_scratch/settings_dirty_harness.json"
	Settings.debug = false
	Settings.setup = { "side": "invaders", "seed": 5 }
	Settings.overlays = { "show_dirty": true }
	Settings.overlay_scopes = { "play": "defenders" }


func run(t: TestContext) -> void:
	await t.frames(2)
	SettingsSandboxProbe.check_defaults(t)
	t.check(Settings.debug, "Debug is back on")
