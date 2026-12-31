extends GameTest
## Ticket #344 rule 8: an arm or the gate never closes on a living person or any vehicle. One under
## it when asked to shut keeps it open, one coming under it while it closes makes it reopen, and it
## shuts once clear. A dead body is no reason to wait.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## In the gate's swing, outward of it (the leaf sweeps here), and well clear of everything.
const IN_GATE := Vector2(236, -325)
const CLEAR := Vector2(236, -120)
## Under the out arm, and where the car parks clear of both arms.
const UNDER_ARM := Vector2(75, -290)
## A car's middle with only its tail in the gate's swing, clear of the booth and posts.
const CAR_IN_GATE := Vector2(210, -458)
const CAR_CLEAR := Vector2(75, 150)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint part never closes on a person or a vehicle",
		"description": "A civilian or a car under the gate or an arm holds it open; coming "
			+ "under one that is closing reopens it; each shuts once clear, and past a dead body.",
		"tags": ["checkpoint", "objects", "arm", "gate"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", Maps.at(CLEAR.x, CLEAR.y), civilian)
	s.actor(&"driver", &"puppet", Maps.at(-100, 700), civilian)
	s.actor(&"dead", &"puppet", Maps.at(-100, 800), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	await _gate(t, checkpoint.gate)
	await _gate_over_a_car(t, checkpoint.gate, car)
	await _arm(t, checkpoint, car)
	await _arm_over_a_person(t, checkpoint.arm_out, car)


## The gate with someone in its swing.
func _gate(t: TestContext, gate: CheckpointPart) -> void:
	var walker := t.actor(&"walker") as Node2D
	var at := func(point: Vector2): walker.global_position = Maps.at(point.x, point.y)
	gate.request_open(walker)
	await t.seconds(1.2)
	at.call(IN_GATE)
	await t.frames(3)
	gate.request_close()
	await t.seconds(1.5)
	t.check(gate.is_open(), "the gate stays open on someone standing under it")
	at.call(CLEAR)
	await t.seconds(1.2)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "the gate shuts once they are clear")

	gate.request_open(walker)
	await t.seconds(1.2)
	var since := t.events.size()
	gate.request_close()
	await t.seconds(0.35)
	var half := gate.open_amount()
	t.check(half > 0.2 and half < 0.95, "the gate is closing (%.2f)" % half)
	at.call(IN_GATE)
	await t.seconds(0.1)
	await t.seconds(1.2)
	t.check(gate.is_open(), "someone coming under it makes it reopen")
	t.check(_stages(t, since).has(&"reopen"), "it posts that it reopens")
	at.call(CLEAR)
	await t.seconds(1.3)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "and shuts once clear")

	# a dead body under it holds nothing open
	gate.request_open(walker)
	await t.seconds(1.2)
	var dead := t.actor(&"dead")
	dead.global_position = Maps.at(IN_GATE.x, IN_GATE.y)
	await t.frames(2)
	dead.health.take_damage(1.0e6)
	await t.frames(3)
	gate.request_close()
	await t.seconds(1.3)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "a dead body does not hold the gate")


## The out arm with a car under it: the in arm shuts, the out arm waits.
func _arm(t: TestContext, checkpoint: Checkpoint, car: Node2D) -> void:
	var out: CheckpointPart = checkpoint.arm_out
	var inward: CheckpointPart = checkpoint.arm_in
	for arm: CheckpointPart in [out, inward]:
		arm.request_open(car)
	await t.seconds(1.2)
	await VehicleRide.move_vehicle(t, car, Maps.at(UNDER_ARM.x, UNDER_ARM.y), -PI * 0.5)
	out.request_close()
	inward.request_close()
	await t.seconds(1.5)
	t.check(out.is_open(), "the out arm stays up over the car")
	t.expect_near(inward.open_amount(), 0.0, 0.001, "the in arm, clear, comes down")
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	await t.seconds(1.2)
	t.expect_near(out.open_amount(), 0.0, 0.001, "the out arm comes down once the car is gone")

	out.request_open(car)
	await t.seconds(1.2)
	var since := t.events.size()
	out.request_close()
	await t.seconds(0.35)
	t.check(out.open_amount() < 0.95, "the arm is coming down (%.2f)" % out.open_amount())
	await VehicleRide.move_vehicle(t, car, Maps.at(UNDER_ARM.x, UNDER_ARM.y), -PI * 0.5)
	await t.seconds(1.2)
	t.check(out.is_open(), "a car coming under it makes it lift again")
	t.check(_stages(t, since).has(&"reopen"), "it posts that it reopens")
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	await t.seconds(1.3)
	t.expect_near(out.open_amount(), 0.0, 0.001, "and it shuts once clear")


## The gate with a car in its swing.
func _gate_over_a_car(t: TestContext, gate: CheckpointPart, car: Node2D) -> void:
	var walker := t.actor(&"walker") as Node2D
	walker.global_position = Maps.at(CLEAR.x, CLEAR.y)
	gate.request_open(walker)
	await t.seconds(1.2)
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_IN_GATE.x, CAR_IN_GATE.y), -PI * 0.5)
	gate.request_close()
	await t.seconds(1.5)
	t.check(gate.is_open(), "the gate stays open on a car standing in its swing")
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	await t.seconds(1.3)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "the gate shuts once the car is gone")


## The out arm with a civilian under its boom, standing there or stepping in as it falls.
func _arm_over_a_person(t: TestContext, arm: CheckpointPart, car: Node2D) -> void:
	var walker := t.actor(&"walker") as Node2D
	var at := func(point: Vector2): walker.global_position = Maps.at(point.x, point.y)
	arm.request_open(car)
	await t.seconds(1.2)
	at.call(UNDER_ARM)
	await t.frames(3)
	arm.request_close()
	await t.seconds(1.5)
	t.check(arm.is_open(), "the arm stays up over someone standing under it")
	at.call(CLEAR)
	await t.seconds(1.3)
	t.expect_near(arm.open_amount(), 0.0, 0.001, "and comes down once they are clear")

	arm.request_open(car)
	await t.seconds(1.2)
	var since := t.events.size()
	arm.request_close()
	await t.seconds(0.35)
	at.call(UNDER_ARM)
	await t.seconds(1.2)
	t.check(arm.is_open(), "someone coming under it makes it lift again")
	t.check(_stages(t, since).has(&"reopen"), "it posts that it reopens")
	at.call(CLEAR)
	await t.seconds(1.3)
	t.expect_near(arm.open_amount(), 0.0, 0.001, "and it shuts once clear")


## The `checkpoint` stages posted since event `since`.
func _stages(t: TestContext, since: int) -> Array:
	var out := []
	for event in t.events.slice(since):
		if event["topic"] == &"checkpoint":
			out.append(event["data"]["stage"])
	return out
