extends GameTest
## StaticLedger (interface 11): overriding a name the target has no property by is an error naming
## the target, on a script, an autoload and `Engine` alike, a constant's or a method's name
## included, so a renamed tunable never leaves a test passing on the default. A static var named
## through an instance is a property of it.

const Probe := preload("res://tests/_general/static_ledger_probe.gd")
const PROBE := "StaticLedger: res://tests/_general/static_ledger_probe.gd has no property"


func describe() -> Dictionary:
	return {
		"name": "Overriding an unknown property is an error",
		"tags": ["statics", "ledger", "log"],
		"timeout": 4.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	t.verdict.expect_log(
		"StaticLedger: res://scenes/physics/blood/blood_config.gd has no property 'no_such_knob'"
	)
	t.verdict.expect_log(
		"StaticLedger: res://scenes/general/despawner.gd has no property 'no_such_cap'"
	)
	t.verdict.expect_log("%s 'FIXED'" % PROBE)
	t.verdict.expect_log("%s 'dirty_it'" % PROBE)
	t.verdict.expect_log("%s 'reset'" % PROBE)
	t.verdict.expect_log("StaticLedger: Engine has no property 'no_such_scale'")
	StaticLedger.override(BloodConfig, &"no_such_knob", false)
	StaticLedger.override(Despawner, &"no_such_cap", 1)
	StaticLedger.override(Engine, &"no_such_scale", 2.0)
	StaticLedger.override(Probe, &"FIXED", 2)
	StaticLedger.override(Probe, &"dirty_it", false)
	var probe: RefCounted = Probe.new()
	StaticLedger.override(probe, &"reset", false)
	StaticLedger.override(probe, &"dirty", true)
	t.check(Probe.dirty, "a static var is set through an instance")
	StaticLedger.override(probe, &"dirty", false)
	await t.seconds(0.5)
	t.check(true, "reached the end with the errors expected")
