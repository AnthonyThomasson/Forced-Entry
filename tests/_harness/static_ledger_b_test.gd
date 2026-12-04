extends GameTest
## Harness self-test, second of an ordered pair (runs after static_ledger_a_test): what that test
## overrode mid-run is back, and the reset it registered (twice over) has run once.

const Probe := preload("res://tests/_general/static_ledger_probe.gd")
## The despawner's declared cap.
const CAP := 1000


func describe() -> Dictionary:
	return {
		"name": "The test before's mid-run override and reset are undone (2/2)",
		"tags": ["harness", "statics", "ledger"],
		"internal": true,
		"timeout": 3.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	await t.frames(2)
	t.check(BloodConfig.enabled, "BloodConfig.enabled is back on")
	t.expect_eq(Despawner.max_scene_objects, CAP, "the despawner's cap is back")
	t.check(not Probe.dirty, "the probe was reset")
	# Alone (the test before not run in this process) the probe was never dirtied.
	if Probe.resets > 0:
		t.expect_eq(Probe.resets, 1, "the reset registered twice ran once")
