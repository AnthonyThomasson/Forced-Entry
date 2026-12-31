extends GameTest
## Ticket #344 rule 7: a car the line let through is stopped by it again once its civilian has got
## out or been killed at the wheel, and an empty car stays stopped by it after it is given a new 3D
## body (moved under another node).

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a car's centre stops: the line's city face and half its length.
const STOP_Y := -250.0 + 16.0 + 110.0
const START := Vector2(75, 250)


func describe() -> Dictionary:
	return {
		"name": "The unseen line stops a car once it is empty",
		"description": "A civilian gets out of their car and the empty car, thrown at the line, is "
			+ "stopped; moved under another node, it is stopped again; so is the car of a civilian "
			+ "killed at the wheel.",
		"tags": ["checkpoint", "vehicle", "line"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(START.x, START.y), -PI * 0.5)
	s.actor(&"driver", &"puppet", Maps.at(-150, 800), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left")
				and car.driver() == t.actor(&"driver"),
			"the civilian takes the wheel",
	):
		return
	await t.seconds(0.5)
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out"):
		return
	await VehicleRide.place(t, &"driver", Maps.at(-150, 800))
	await _thrown(t, car, "the car its civilian got out of")

	var holder := Node2D.new()
	t.world.add_child(holder)
	car.reparent(holder)
	await t.frames(TwinSpace.PARK_SPREAD + 2)
	await _thrown(t, car, "the same car under another node")

	await VehicleRide.move_vehicle(t, car, Maps.at(START.x, START.y), -PI * 0.5)
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left")
				and car.driver() == t.actor(&"driver"),
			"the civilian takes the wheel again",
	):
		return
	await t.seconds(0.5)
	t.actor(&"driver").health.take_damage(1.0e6)
	t.check(car.driver() == null, "killed, the civilian no longer holds the wheel")
	await _thrown(t, car, "the car its civilian was killed in")


## The empty car, thrown at the line from the start point, ends on the city side of it.
func _thrown(t: TestContext, car: Node2D, what: String) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(START.x, START.y), -PI * 0.5)
	car.linear_velocity = Maps.dir(0, -500)
	var nearest := _own(car).y
	for i in 90:
		await t.frames(1)
		nearest = minf(nearest, _own(car).y)
	var y := _own(car).y
	t.check(y >= STOP_Y - 6.0, "%s ends this side (%.0f)" % [what, y])
	t.check(nearest <= STOP_Y + 30.0, "%s reached the line (nearest %.0f)" % [what, nearest])


func _own(car: Node2D) -> Vector2:
	return Maps.frame().affine_inverse() * car.global_position
