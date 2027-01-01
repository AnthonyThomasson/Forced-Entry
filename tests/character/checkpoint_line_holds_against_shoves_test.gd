extends GameTest
## Ticket #344 rule 7: no shove puts a fighter past the unseen line: a frag blast behind it, a huge
## knockback, a door swinging into it, or a civilian's car driven into it (the line lets the car
## past; the fighter pinned against it stops the car).

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a body's centre stops: the line's city face and its radius. A car bearing on a body
## squeezes it a few px into that face (the line itself is 16 px further on).
const STOP_Y := -250.0 + 16.0 + 14.0
const SQUEEZE := 6.0
## Where the fighters stand, pressed close to the line.
const BLASTED := Vector2(-120, STOP_Y + 2.0)
const PUSHED := Vector2(-20, STOP_Y + 2.0)
const RUN_OVER := Vector2(75, STOP_Y + 2.0)
## A door's hinge on the city side of its fighter, the leaf along +x, opening toward the line.
const HINGE := Vector2(170, -190)
const NUDGED := Vector2(200, -210)


func describe() -> Dictionary:
	return {
		"name": "No shove puts a fighter past the unseen line",
		"description": "Fighters at the line take a frag blast, a huge knockback, a door swung "
			+ "into them and a civilian's car driving into one; none ends past it.",
		"tags": ["checkpoint", "character", "line", "blast", "door", "vehicle"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.vehicle(&"car", &"car", Maps.at(75, 500), -PI * 0.5)
	var strong := { "faction": Factions.INVADER, "health:maximum": 1.0e6 }
	s.actor(&"blasted", &"puppet", Maps.at(BLASTED.x, BLASTED.y), strong)
	s.actor(&"pushed", &"puppet", Maps.at(PUSHED.x, PUSHED.y), strong)
	s.actor(&"run_over", &"puppet", Maps.at(RUN_OVER.x, RUN_OVER.y), strong)
	s.actor(&"nudged", &"puppet", Maps.at(NUDGED.x, NUDGED.y), strong)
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
	await _door(t)
	var spec := GrenadeConfig.blast_spec(&"frag")
	spec.fragments.count = 0
	spec.blast.impulse = 1.0e6
	Explosion.frag(Maps.at(BLASTED.x, BLASTED.y + 50.0), t.world.house, null, spec)
	Knockback.push(t.actor(&"pushed"), Maps.dir(0, -1.0e6))
	await t.seconds(1.0)
	for id: StringName in [&"blasted", &"pushed"]:
		_this_side(t, id)

	# the blast slid this one along the line: back into the car's path
	await VehicleRide.place(t, &"run_over", Maps.at(RUN_OVER.x, RUN_OVER.y))
	await _run_at(t, car, 0.0)
	# and one met short of the line, so the car carries it there
	await VehicleRide.place(t, &"run_over", Maps.at(RUN_OVER.x, RUN_OVER.y + 70.0))
	await _run_at(t, car, 90.0)


## The civilian drives from own y `from` at the fighter in the lane, slowly enough to leave it alive
## (a car rolls over a body), and holds the throttle against it.
func _run_at(t: TestContext, car: Node2D, from: float) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(RUN_OVER.x, from), -PI * 0.5)
	var drive := VehicleRide.hold(160.0, 0.0, 4.0)
	await VehicleRide.hold_speed(t, &"driver", car, drive)
	if not t.require(not t.actor(&"run_over").health.is_dead, "the fighter is alive"):
		return
	_this_side(t, &"run_over")
	var front: float = (Maps.frame().affine_inverse() * car.global_position).y - 110.0
	t.check(front < 0.0, "the car came at the fighter (its nose at %.0f)" % front)
	t.check(
		front > RUN_OVER.y,
		"and stops on the fighter pinned to the line, as at a wall (nose at %.0f)" % front,
	)


## A door swung into the fighter between it and the line.
func _door(t: TestContext) -> void:
	var door := DoorFactory.spawn(
		{
			"name": "swung", "pos": Maps.at(HINGE.x + 20.0, HINGE.y),
			"hinge": Maps.at(HINGE.x, HINGE.y), "swing_into": Maps.dir(0, -1),
		},
		WorldGen.door_definition("hollow", "flush"),
		t.world.house,
	)
	await t.frames(3)
	var before := (t.actor(&"nudged") as Node2D).global_position
	door.toggle(null)
	await t.seconds(1.0)
	t.check(
		(t.actor(&"nudged") as Node2D).global_position.distance_to(before) > 3.0,
		"the door shoved the fighter",
	)
	_this_side(t, &"nudged")


func _this_side(t: TestContext, id: StringName) -> void:
	var y := (Maps.frame().affine_inverse() * (t.actor(id) as Node2D).global_position).y
	t.check(y >= STOP_Y - SQUEEZE, "%s is not put past the line (y %.0f)" % [id, y])
