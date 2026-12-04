extends GameTest
## Harness self-test, first of an ordered pair: overrides made mid-run through the `StaticLedger`
## (a script's static and an autoload's property) and a reset registered mid-run, left to the
## world's restore. static_ledger_b_test then checks all are undone.

const Probe := preload("res://tests/_general/static_ledger_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A mid-run override and reset are listed (1/2)",
		"tags": ["harness", "statics", "ledger"],
		"internal": true,
		"timeout": 3.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	await t.frames(2)
	StaticLedger.override(BloodConfig, &"enabled", false)
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	Probe.dirty_it()
	t.check(not BloodConfig.enabled, "BloodConfig.enabled is overridden off mid-run")
	t.expect_eq(Despawner.max_scene_objects, 7, "the despawner's cap is overridden mid-run")
	t.check(Probe.dirty, "the probe is dirty")
