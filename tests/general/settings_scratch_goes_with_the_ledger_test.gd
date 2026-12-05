extends GameTest
## Testing: building a world registers the removal of the settings scratch file with the
## `StaticLedger` (interface 11), so what a test saved is deleted by that world's restore: here a
## second world's, built beside this one, though this one's build registered it already.

const TestWorld := preload("res://scenes/testing/test_world.gd")


func describe() -> Dictionary:
	return {
		"name": "A saved settings scratch file goes with the world's restore",
		"tags": ["statics", "ledger", "settings"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	var scratch := TestWorld.settings_scratch()
	var world := TestWorld.new()
	world.name = "SecondWorld"
	t.world.get_parent().add_child(world)
	# Far from this test's own arena: two worlds share the physics space.
	await world.build(TestSetup.new().arena(Rect2(4000, 4000, 120, 120)))
	# a save on any other path would overwrite the live settings file
	if t.expect_eq(Settings.path, scratch, "premise: Settings saves to the scratch file"):
		Settings.save()
		t.check(FileAccess.file_exists(scratch), "premise: the save wrote it")
		world.restore()
		t.check(not FileAccess.file_exists(scratch), "the world's restore deleted it")
	else:
		world.restore()
	world.queue_free()
	await t.frames(2)
