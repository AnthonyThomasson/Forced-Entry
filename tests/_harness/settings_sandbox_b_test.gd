extends GameTest
## Harness self-test, second of an ordered pair (runs after settings_sandbox_a_test, which left
## every Settings static changed): each Settings static, found by reflecting over the script, is at
## the default its declaration gives, the path apart, which is the runner's scratch file
## (`SettingsSandboxProbe`). The statics are never named but for Debug, whose default is one
## decision (on). Alone it would pass on `restore()`; settings_sandbox_dirty_test proves the reset.

const SettingsSandboxProbe := preload("res://tests/_harness/settings_sandbox_probe.gd")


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
	if not SettingsSandboxProbe.check_defaults(t):
		return
	t.check(Settings.debug, "Debug's default is on, with no test-only value")
	t.check(not FileAccess.file_exists(Settings.path), "the test before left no file")
