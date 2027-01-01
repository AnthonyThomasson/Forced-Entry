extends GameTest
## Ticket #344 rule 8 with #346's rest (`docs/vehicles.md` V11): an arm or the gate never closes on
## a car left asleep where it closes, empty and doing no per-frame work, and shuts once the car has
## gone.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const UNDER_ARM := Vector2(75, -290)
## A car's middle with only its tail in the gate's swing, clear of the booth and posts.
const CAR_IN_GATE := Vector2(210, -458)
const CAR_CLEAR := Vector2(75, 150)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint part never closes on a car at rest",
		"description": "A car left asleep under an arm, then in the gate's swing, holds it open; "
			+ "it shuts once the car is gone.",
		"tags": ["checkpoint", "objects", "arm", "gate", "vehicle"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", Maps.at(236, -120), civilian)
	s.actor(&"driver", &"puppet", Maps.at(-100, 700), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	await _under_the_arm(t, checkpoint.arm_out, car)
	# the barriers along the road's edge and the wall leave no room a car could rest in
	for barrier: Node in checkpoint.find_children("exit_barrier_*", "", false, false):
		barrier.queue_free()
	await t.frames(2)
	await _in_the_gates_swing(t, checkpoint.gate, car)


## The civilian drives in under the raised arm and leaves the car there.
func _under_the_arm(t: TestContext, arm: CheckpointPart, car: Node2D) -> void:
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	t.check(arm.request_open(car), "the arm opens")
	await t.seconds(1.2)
	await VehicleRide.move_vehicle(t, car, Maps.at(UNDER_ARM.x, UNDER_ARM.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out under it"):
		return
	await VehicleRide.place(t, &"driver", Maps.at(-100, 700))
	await _held_then_shut(t, arm, car, "the arm")


## The empty car, left with its tail in the open gate's swing.
func _in_the_gates_swing(t: TestContext, gate: CheckpointPart, car: Node2D) -> void:
	t.check(gate.request_open(t.actor(&"walker")), "the gate opens")
	await t.seconds(1.2)
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_IN_GATE.x, CAR_IN_GATE.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	await _held_then_shut(t, gate, car, "the gate")


## With `car` at rest where `part` closes, it stays open; with the car gone it shuts.
func _held_then_shut(t: TestContext, part: CheckpointPart, car: Node2D, what: String) -> void:
	await t.frames(2)
	if not t.require(
			await t.until(func(): return car.sleeping and not car.is_physics_processing(), 8.0),
			"premise: the car is at rest where %s closes" % what,
	):
		return
	part.request_close()
	await t.seconds(1.5)
	t.check(part.is_open(), "%s stays open over the car at rest" % what)
	t.check(car.sleeping, "%s leaves the car asleep" % what)
	await VehicleRide.move_vehicle(t, car, Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	await t.seconds(1.3)
	t.expect_near(part.open_amount(), 0.0, 0.001, "%s shuts once the car is gone" % what)
