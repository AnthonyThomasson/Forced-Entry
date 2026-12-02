extends GameTest
## Harness self-test, second of an ordered pair (runs after settings_sandbox_a_test, which left
## every Settings static changed): each Settings static, found by reflecting over the script, is at
## the default its declaration gives, the path apart, which is the runner's scratch file. The
## statics are never named but for Debug, whose default is one decision (on).

const TestWorld := preload("res://scenes/testing/test_world.gd")


func describe() -> Dictionary:
	return {
		"name": "Every Settings static is at its default again (2/2)",
		"tags": ["harness", "statics", "settings"],
		"internal": true,
		"timeout": 3.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	await t.frames(2)
	var settings: Script = Settings
	var declared := _declared_defaults(settings)
	if not t.require(declared.size() > 1, "settings.gd declares statics, read by reflection"):
		return
	for prop: String in declared:
		var want: Variant = TestWorld.settings_scratch() if prop == "path" else declared[prop]
		t.expect_eq(settings.get(prop), want, "Settings.%s is at its default" % prop)
	t.check(Settings.debug, "Debug's default is on, with no test-only value")
	t.check(not FileAccess.file_exists(Settings.path), "the test before left no file")


## The value each static of Settings has as declared: a fresh compile of settings.gd's own source
## (without its `class_name`, which is taken) starts every static at its initializer.
func _declared_defaults(settings: Script) -> Dictionary:
	var fresh := GDScript.new()
	var source: String = settings.source_code
	fresh.source_code = source.replace("class_name Settings", "")
	var out := {}
	if fresh.reload() != OK:
		return out
	for info in settings.get_property_list():
		if info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[info["name"]] = fresh.get(info["name"])
	return out
