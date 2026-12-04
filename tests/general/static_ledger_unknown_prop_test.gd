extends GameTest
## StaticLedger (interface 11): overriding a name the target has no property by is an error, on a
## script, an autoload and `Engine` alike, so a renamed tunable never leaves a test passing on the
## default.


func describe() -> Dictionary:
	return {
		"name": "Overriding an unknown property is an error",
		"tags": ["statics", "ledger", "log"],
		"timeout": 4.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	t.verdict.expect_log("StaticLedger: blood_config.gd has no property 'no_such_knob'")
	t.verdict.expect_log("StaticLedger: Node has no property 'no_such_cap'")
	t.verdict.expect_log("StaticLedger: Engine has no property 'no_such_scale'")
	StaticLedger.override(BloodConfig, &"no_such_knob", false)
	StaticLedger.override(Despawner, &"no_such_cap", 1)
	StaticLedger.override(Engine, &"no_such_scale", 2.0)
	await t.seconds(0.5)
	t.check(true, "reached the end with the errors expected")
