extends GameTest
## Ticket #344 rule 8: a checkpoint's two arms and its gate open and close smoothly on a granted
## request over their times (an arm 0.95 s, the gate 0.9 s), say so through `changed`, and post
## the `checkpoint` topic (interface 10) at each stage.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## The brief's numbers.
const ARM_TIME := 0.95
const GATE_TIME := 0.9


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's arms and gate open and close smoothly",
		"description": "A civilian opens the gate, a civilian-driven car the arms; each takes its "
			+ "time both ways, is half way at half time, and posts open, opened, close and closed.",
		"tags": ["checkpoint", "objects", "arm", "gate"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(75, 0), -PI * 0.5)
	s.actor(&"walker", &"puppet", Maps.at(236, -120), { "faction": Factions.CIVILIAN })
	s.actor(&"driver", &"puppet", Maps.at(0, 100), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	await _moves(t, checkpoint.gate, t.actor(&"walker"), GATE_TIME, &"gate")
	await _moves(t, checkpoint.arm_out, car, ARM_TIME, &"arm")
	await _moves(t, checkpoint.arm_in, car, ARM_TIME, &"arm")


## `part` opens for `by` over `time` s and closes again over the same, posting each stage.
func _moves(t: TestContext, part: Node2D, by: Node, time: float, kind: StringName) -> void:
	var name := String(part.name)
	var changes := [0]
	var count := func(): changes[0] += 1
	part.changed.connect(count)
	var since := t.events.size()
	t.check(not part.is_open(), "%s starts shut" % name)
	t.expect_near(part.open_amount(), 0.0, 0.001, "%s starts at 0" % name)
	t.check(part.request_open(by), "%s grants the request" % name)
	await t.seconds(time * 0.5)
	t.expect_near(part.open_amount(), 0.5, 0.15, "%s is about half way at half time" % name)
	t.check(not part.is_open(), "%s is not open yet" % name)
	await t.seconds(time * 0.5 - 0.1)
	t.check(not part.is_open(), "%s is not open just short of its time" % name)
	await t.seconds(0.25)
	t.check(part.is_open(), "%s is open after its time" % name)
	t.expect_near(part.open_amount(), 1.0, 0.001, "%s is at 1" % name)
	await t.seconds(3.0)
	t.check(part.is_open(), "%s stays open until asked to shut" % name)
	part.request_close()
	await t.seconds(time * 0.5)
	t.expect_near(part.open_amount(), 0.5, 0.15, "%s closes about half way at half time" % name)
	await t.seconds(time * 0.5 + 0.15)
	t.expect_near(part.open_amount(), 0.0, 0.001, "%s is shut after its time" % name)
	t.check(changes[0] > 20, "%s says it changed as it moves (%d times)" % [name, changes[0]])
	part.changed.disconnect(count)
	var stages := []
	for event in t.events.slice(since):
		if event["topic"] == &"checkpoint":
			stages.append(event["data"]["stage"])
			t.expect_eq(event["data"]["part"], kind, "the event names the part")
			t.check(
				(event["data"]["position"] as Vector2).distance_to(part.global_position) < 300.0,
				"the event is posted at %s" % name,
			)
	t.expect_eq(
		stages, [&"open", &"opened", &"close", &"closed"], "%s posts its stages in order" % name
	)
