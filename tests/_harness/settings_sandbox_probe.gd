extends RefCounted
## What the settings sandbox tests judge by: every static of `Settings`, found by reflecting over
## the script (no field is named), is at the default its declaration gives, `path` on the scratch
## file. Two readings of the defaults, so one wrong source cannot pass: `SettingsSandbox.defaults()`
## (what the world resets to) and an anchor that needs no compile, every Dictionary-typed static
## empty (settings.gd declares each so).

const SettingsSandbox := preload("res://scenes/testing/settings_sandbox.gd")
const TestWorld := preload("res://scenes/testing/test_world.gd")


## Check every `Settings` static on `t`; false when there were none to check (the test ended).
static func check_defaults(t: TestContext) -> bool:
	var settings: Script = Settings
	var declared := SettingsSandbox.defaults()
	if not t.require(declared.size() > 1, "settings.gd declares statics, read by reflection"):
		return false
	for prop: String in declared:
		var want: Variant = TestWorld.settings_scratch() if prop == "path" else declared[prop]
		t.expect_eq(settings.get(prop), want, "Settings.%s is at its default" % prop)
		if declared[prop] is Dictionary:
			t.check((settings.get(prop) as Dictionary).is_empty(), "Settings.%s is empty" % prop)
	return true
