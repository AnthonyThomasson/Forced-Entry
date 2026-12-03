extends GameTest
## Harness self-test, first of an ordered pair (`--self-test` runs a folder's tests in id order, in
## one process): leaves every Settings static changed, as tests do, by plain assignment, by a
## mutator that edits a dict in place and by `Settings.load_file` of a file it wrote.
## settings_sandbox_b_test then sees every one of them at its declared default.


func describe() -> Dictionary:
	return {
		"name": "A test changes every Settings static (1/2)",
		"tags": ["harness", "statics", "settings"],
		"internal": true,
		"timeout": 3.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	await t.frames(2)
	# Checked first, and the test ends on a miss: a save below would overwrite the live file.
	if not t.require(
		Settings.path.begins_with("user://test_scratch/"), "Settings.path is the scratch file"
	):
		return
	# A file this test writes and loads: every field it names comes back changed.
	var file := FileAccess.open(Settings.path, FileAccess.WRITE)
	if not t.require(file != null, "the scratch file can be written"):
		return
	file.store_string(JSON.stringify({
		"debug": false,
		"setup": { "side": "invaders", "seed": 41 },
		"overlays": { "show_loaded": true },
		"overlay_scopes": { "play": "invaders" },
	}))
	file.close()
	Settings.load_file()
	t.check(not Settings.debug, "load_file took the file's Debug (off)")
	t.check(Settings.setup.has("seed"), "load_file took the file's setup")
	t.check(Settings.overlays.has("show_loaded"), "load_file took the file's overlays")
	t.check(Settings.overlay_scopes.has("play"), "load_file took the file's overlay scopes")
	# A mutator edits the dicts in place, and a plain assignment leaves its value behind.
	Settings.set_overlay("show_mutated", true)
	Settings.set_overlay_scope("watch", "defenders")
	Settings.setup = { "side": "defenders" }
	Settings.debug = true
	Settings.debug = false
	Settings.path = "user://settings_harness_leak.json"
