extends GameTest
## Ticket #360 with #344's jersey barriers (`docs/checkpoints.md` CP10, `docs/vehicles.md` V13):
## a barrier's wide foot tops out just over a vehicle's raised hull, and is no ramp for it. A car
## and a van sent into built barriers at slants and speeds, driven into them with the throttle held,
## and sent into a car parked by the right wall and the sign, never rise past 9 px, come to rest
## with every wheel down and drive off again.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The most (px) a vehicle rises over anything it meets on the ground (V13).
const RISE := 9.0
## How far (px) a vehicle backs or drives in the second its driver holds the pedal, at the least.
const OFF := 30.0
## The road face of the barriers along the other side, own x.
const FACE := -156.0
const DRIVERS := { &"car": &"one", &"van": &"two" }
const AWAY := { &"car": Vector2(-90, 830), &"van": Vector2(80, 830) }
## A floor as high as a sidewalk's kerb (px), and a crash into the barriers from on it, as one of
## `CRASHES`.
const KERB := 3.0
const FROM_A_KERB := [35.0, 880.0, -106.0]
## A car parked between the booth's sign and the right wall.
const BY_THE_SIGN := Vector2(200, -20)
## Into the barriers with nothing held, each `[slant (deg off straight up the road), speed (px/s),
## the barrier's own y it is aimed at]`.
const CRASHES := {
	&"car": [[10.0, 1280.0, -40.0], [20.0, 1280.0, -40.0], [50.0, 880.0, -106.0]],
	&"van": [[50.0, 880.0, -40.0], [35.0, 880.0, -172.0], [20.0, 600.0, -106.0]],
}
## Driven into them from alongside with the pedals held, each `[slant, throttle, steer]`.
const PUSHES := [[3.0, 1.0, 0.0], [10.0, 0.3, 0.0], [15.0, 1.0, -1.0]]
## Into the parked car, each `[slant toward the right (deg), speed]`.
const BESIDE := [[0.0, 880.0], [20.0, 600.0], [35.0, 880.0]]


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's barriers are not climbed",
		"description": "A car and a van crashed and driven into built barriers, and into a car "
			+ "parked by the right wall, rise at most 9 px, rest on all four wheels and drive off.",
		"tags": ["checkpoint", "vehicle", "barrier", "3d", "suspension", "crash"],
		"timeout": 250.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	for kind: StringName in DRIVERS:
		s.vehicle(kind, kind, Maps.at(AWAY[kind].x, AWAY[kind].y), -PI * 0.5)
	s.vehicle(&"parked", &"car", Maps.at(205, 850), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"one", &"puppet", Maps.at(-200, 950), civilian)
	s.actor(&"two", &"puppet", Maps.at(-200, 900), civilian)


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	for kind: StringName in DRIVERS:
		var car := t.vehicle(kind) as Node2D
		if not t.require(
				await VehicleRide.board_by(t, DRIVERS[kind], car, &"front_left"),
				"the %s's driver gets in" % kind,
		):
			return
		await _put(t, car, AWAY[kind], 0.0)
	for kind: StringName in DRIVERS:
		for crash: Array in CRASHES[kind]:
			await _crash(t, kind, crash)
		await _crash_raised(t, kind)
		for push: Array in PUSHES:
			await _push(t, kind, push)
		await _put(t, t.vehicle(kind) as Node2D, AWAY[kind], 0.0)
	var parked := t.vehicle(&"parked") as Node2D
	for kind: StringName in DRIVERS:
		for way: Array in BESIDE:
			await _beside(t, parked, kind, way)
		await _put(t, t.vehicle(kind) as Node2D, AWAY[kind], 0.0)


## The `kind` sent into the barriers with nothing held.
func _crash(t: TestContext, kind: StringName, crash: Array) -> void:
	var what := "a %s crashed at %.0f deg and %.0f" % [kind, crash[0], crash[1]]
	var car := t.vehicle(kind) as Node2D
	var heading := Vector2(0, -1).rotated(-deg_to_rad(crash[0]))
	var from := Vector2(FACE - 10.0, crash[2]) - heading * 300.0
	from.x = minf(from.x, 180.0)
	await _put(t, car, from, -float(crash[0]))
	var heard := _crashes(t)
	car.linear_velocity = Maps.dir(heading.x, heading.y) * float(crash[1])
	var seen := await _watch(t, car, 150)
	t.check(seen["left"] <= FACE + 2.0, "%s meets the barriers (%.0f)" % [what, seen["left"]])
	if float(crash[1]) * sin(deg_to_rad(crash[0])) > 400.0:
		t.check(_crashes(t) > heard, "%s: the crash is heard" % what)
	await _settles(t, kind, seen, what)


## The `kind` crashed into them with its wheels on a kerb's height, its body over their feet: the
## crash is heard all the same.
func _crash_raised(t: TestContext, kind: StringName) -> void:
	var what := "a %s crashed into them from on a kerb" % kind
	var car := t.vehicle(kind) as Node2D
	await _put(t, car, AWAY[kind], 0.0)
	var slab := Street.raise(t, Rect2(Maps.at(FACE, -300.0), Vector2(356.0, 640.0)), KERB)
	var heading := Vector2(0, -1).rotated(-deg_to_rad(FROM_A_KERB[0]))
	var from := Vector2(FACE - 10.0, FROM_A_KERB[2]) - heading * 300.0
	from.x = minf(from.x, 180.0)
	await _put(t, car, from, -float(FROM_A_KERB[0]))
	car.set(&"sleeping", false)
	await t.frames(30)
	t.check(Street.height(car) > KERB - 0.5, "premise: %s stands raised (%.1f)" % [
		what, Street.height(car),
	])
	var heard := _crashes(t)
	car.linear_velocity = Maps.dir(heading.x, heading.y) * float(FROM_A_KERB[1])
	var seen := await _watch(t, car, 150)
	t.check(seen["left"] <= FACE + 2.0, "%s meets the barriers (%.0f)" % [what, seen["left"]])
	t.check(_crashes(t) > heard, "%s: the crash is heard" % what)
	t.check(seen["high"] <= RISE, "%s rises at most 9 px (%.1f)" % [what, seen["high"]])
	slab.queue_free()
	await _put(t, car, AWAY[kind], 0.0)


## The `kind`'s driver holds the throttle into the barriers.
func _push(t: TestContext, kind: StringName, push: Array) -> void:
	var what := "a %s driven into them at %.0f deg" % [kind, push[0]]
	var car := t.vehicle(kind) as Node2D
	# alongside them, its nearer corner 8 px off their face
	var half: Vector2 = Street.OUTLINE[kind][0]
	var off := half.y + half.x * sin(deg_to_rad(push[0])) + 8.0
	await _put(t, car, Vector2(FACE + off, 100.0 + half.x), -float(push[0]))
	var driver := t.puppet(DRIVERS[kind])
	driver.drive(push[1], push[2], false)
	var seen := await _watch(t, car, 130)
	driver.drive(0.0, 0.0, false)
	t.check(seen["left"] <= FACE + 2.0, "%s meets the barriers (%.0f)" % [what, seen["left"]])
	await _settles(t, kind, seen, what)


## The `kind` sent into the car parked by the sign and the right wall.
func _beside(t: TestContext, parked: Node2D, kind: StringName, way: Array) -> void:
	var what := "a %s crashed into the parked car at %.0f deg" % [kind, way[0]]
	var car := t.vehicle(kind) as Node2D
	await _put(t, car, AWAY[kind], 0.0)
	await _put(t, parked, BY_THE_SIGN, 0.0)
	var heading := Vector2(0, -1).rotated(deg_to_rad(way[0]))
	await _put(t, car, BY_THE_SIGN - heading * 340.0, way[0])
	var before := parked.global_position
	car.linear_velocity = Maps.dir(heading.x, heading.y) * float(way[1])
	var seen := await _watch(t, car, 150)
	t.check(parked.global_position.distance_to(before) > 5.0, "%s meets it" % what)
	await _settles(t, kind, seen, what)


## Put `car` at rest at own point `at`, turned `slant` deg to the right of straight out, and check
## nothing solid is in it there.
func _put(t: TestContext, car: Node2D, at: Vector2, slant: float) -> void:
	car.linear_velocity = Vector2.ZERO
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), -PI * 0.5 + deg_to_rad(slant))
	car.linear_velocity = Vector2.ZERO
	var body := TwinSpace.leader_of(car)
	var hull := body.get_child(0) as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull.shape
	query.transform = body.global_transform * hull.transform
	query.collision_mask = (body as VehicleBody).collision_mask
	query.exclude = [body.get_rid()]
	t.check(
		t.world.twin_space().space().intersect_shape(query, 1).is_empty(),
		"premise: nothing solid is in the vehicle put at %s turned %.0f" % [at, slant],
	)


## Watch `car` for `frames`: `{ high (px, the most its body rose), left (the least own x of its
## outline) }`.
func _watch(t: TestContext, car: Node2D, frames: int) -> Dictionary:
	var seen := { "high": 0.0, "left": INF }
	for i in frames:
		await t.frames(1)
		seen["high"] = maxf(seen["high"], Street.height(car))
		var own := Maps.frame().affine_inverse() * car.global_transform
		for point in Street.outline(car.get("kind")):
			seen["left"] = minf(seen["left"], (own * point).x)
	return seen


## After a run seen as `seen`: the `kind` rose no higher than it may, stands on all its wheels and
## drives off.
func _settles(t: TestContext, kind: StringName, seen: Dictionary, what: String) -> void:
	var car := t.vehicle(kind) as Node2D
	await t.frames(90)
	t.check(seen["high"] <= RISE, "%s rises at most 9 px (%.1f)" % [what, seen["high"]])
	var down: int = Street.suspension(car).touching.count(true)
	t.check(
		down == 4,
		"%s rests on all its wheels (%d, %.1f up)" % [what, down, Street.height(car)],
	)
	var driver := t.puppet(DRIVERS[kind])
	var from := car.global_position
	driver.drive(-1.0, 0.0, false)
	await t.frames(60)
	driver.drive(0.0, 0.0, false)
	var moved := car.global_position.distance_to(from)
	t.check(moved >= OFF, "%s drives off (%.0f)" % [what, moved])
	car.linear_velocity = Vector2.ZERO


## How many crashes have been posted.
func _crashes(t: TestContext) -> int:
	return t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash").size()
