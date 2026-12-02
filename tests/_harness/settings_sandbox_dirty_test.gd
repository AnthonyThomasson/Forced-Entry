extends GameTest
## Harness self-test: the reset itself, not `restore()`. `run` leaves Settings dirty by plain
## assignment, as a test or a Main before it would (Debug off, a setup, overlays and overlay scopes
## filled, another path), builds a second world on it and finds every static at its declared default
## and `path` on the scratch file, judged by reflection (`SettingsSandboxProbe`), no field named.
## Without `_reset_settings` that world builds on the dirt and this goes red.
##
## It dirties inside `run`, never in `configure`: the catalog runs every `configure` at discovery,
## in the live process (the test browser's too), so a static assigned there would stay dirty. What
## `run` dirties it puts back, the live values snapshot beforehand.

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
	var snapshot := _snapshot()
	# A path no test or save reads: the dirt must never reach the live settings file.
	Settings.path = "user://test_scratch/settings_dirty_harness.json"
	Settings.debug = false
	Settings.setup = { "side": "invaders", "seed": 5 }
	Settings.overlays = { "show_dirty": true }
	Settings.overlay_scopes = { "play": "defenders" }
	# Far from this test's own arena: two worlds share the physics space.
	var world := TestWorld.new()
	world.name = "TestWorldOnDirt"
	t.world.get_parent().add_child(world)
	await world.build(TestSetup.new().arena(Rect2(4000, 4000, 120, 120)))
	# No early return from here: the dirt and the second world are put away below either way.
	SettingsSandboxProbe.check_defaults(t)
	t.check(Settings.debug, "Debug is back on")
	world.restore()
	world.queue_free()
	await t.frames(2)
	_put_back(snapshot)


## Every static of `Settings`, found by reflection, as it is now (a dict or array copied whole).
func _snapshot() -> Dictionary:
	var settings: Script = Settings
	var out := {}
	for info in settings.get_property_list():
		if info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[info["name"]] = _copy(settings.get(info["name"]))
	return out


func _put_back(snapshot: Dictionary) -> void:
	var settings: Script = Settings
	for prop: String in snapshot:
		settings.set(prop, _copy(snapshot[prop]))


func _copy(value: Variant) -> Variant:
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value
