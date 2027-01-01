extends GameTest
## V6, V13 (#360): a character against a row of checkpoint barriers is pinned there as against a
## wall, although no vehicle collides with the barriers themselves: at a joint of the row, the car
## posts its crash as it meets the character, short of the row, hurts it, and gets no further than
## the row's face.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## The road face of the barriers along the other side, own x, and a joint between two of them, y.
const FACE := -156.0
const JOINT := -139.0
const SPEED := 200.0
## How far (px) the nose starts short of the character.
const SHORT := 20.0
## How long (physics frames) the car is watched.
const WATCHED := 60


func describe() -> Dictionary:
	return {
		"name": "A character against a barrier row is pinned there",
		"tags": ["vehicle", "car", "collision", "character", "checkpoint"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(60, 600), -PI * 0.5)
	s.actor(&"pinned", &"puppet", Maps.at(60, 300))


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car", [&"pinned"]):
		return
	var checkpoint: Checkpoint = await Maps.spawn(t)
	checkpoint.line.queue_free()
	var car := t.vehicle(&"car") as Node2D
	await _set_up(t, car, t.actor(&"pinned"))
	car.linear_velocity = Vector2(-SPEED, 0.0)
	await _watch(t, car, t.actor(&"pinned"))


## The character `who` against the row at the joint, the `car` SHORT of it, nose in.
func _set_up(t: TestContext, car: Node2D, who: Node2D) -> void:
	var radius: float = who.radius
	var stand := Maps.at(FACE + radius + 0.5, JOINT)
	await VehicleRide.place(t, &"pinned", stand)
	var nose := car.to_local(VehicleFrame.edge(car, VehicleFrame.forward(car))).length()
	var from := stand + Vector2(radius + SHORT + nose, 0.0)
	await VehicleRide.move_vehicle(t, car, from, PI)
	t.check(who.global_position.distance_to(stand) < 2.0, "the character stands against the row")


## Watch the `car` come at `who`: when it posts its crash, how far it gets and where it ends.
func _watch(t: TestContext, car: Node2D, who: Node2D) -> void:
	var face: float = Maps.at(FACE, JOINT).x
	var crashed_short := -INF
	var furthest := INF
	for i in WATCHED:
		await t.frames(1)
		var front: float = VehicleFrame.edge(car, VehicleFrame.forward(car)).x
		furthest = minf(furthest, front)
		var crashes: Array = t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash")
		if crashed_short == -INF and not crashes.is_empty():
			crashed_short = front - face
	t.check(
		crashed_short > who.radius,
		"it posts a crash as it meets the character, %.0f px short of the row" % crashed_short,
	)
	t.check(who.health.current < who.health.maximum, "the character is hurt")
	t.check(furthest > face - 4.0, "the car never gets through the row (%.1f)" % (furthest - face))
	t.check(car.speed() < 5.0, "the car comes to rest (%.0f px/s)" % car.speed())
