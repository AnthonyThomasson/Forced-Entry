extends RefCounted
## Shared set-up of the civilians-and-vehicles tests (not a test itself): a walking ground of the
## test's own in the middle of a district's widest parking lot (open floor on every side), and
## vehicles stood on it in the ground's frame. On the sidewalk ground the line walked is y = 0, the
## block lies toward -y (a tower's face at y = -40) and the road toward +y (the curb at y = 40): a
## sidewalk 80 px across.
## `const Cars := preload("res://tests/_ai/civilian_car_probe.gd")`

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## The ring's half length along the road; its far side lies `DEEP` toward the block.
const HALF := 130.0
const DEEP := 150.0
## How near (px) a body's middle may come to a vehicle's outline without being against it: the
## body's radius is 14.
const AGAINST := 13.0
## What its middle keeps off a vehicle it goes round (its feet reach past its body), and off one
## it walks by.
const ROUNDING := 20.0
const PASSING := 16.0
## Past this far (px) along the road it is past what stands at 0.
const PAST := 100.0
## Where each vehicle stands while it is out of the way, in the road's frame.
const AWAY := { &"car": Vector2(-20_000, 0), &"van": Vector2(-20_000, 1000) }


## The frame the grounds are laid in: the middle of `district`'s largest lot, or the identity when
## it has none.
static func frame(district: Node2D) -> Transform2D:
	var best := Rect2()
	for lot: Dictionary in DistrictReads.get_lots(district):
		if (lot["rect"] as Rect2).get_area() > best.get_area():
			best = lot["rect"]
	return Transform2D(0.0, best.get_center()) if best.has_area() else Transform2D.IDENTITY


## A ring with its side along the road on the line y = 0, its two near corners in the blocks
## `blocks` (the same: a sidewalk; else a crossing), and `solids` (rects in the road's frame).
static func ring(at: Transform2D, blocks := [0, 0], solids: Array = []) -> CivilianGround:
	var ground := Ground.of(
		at,
		[Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(HALF, -DEEP), Vector2(-HALF, -DEEP)],
		[blocks[0], blocks[1], blocks[1], blocks[0]],
		[[0, 1], [1, 2], [2, 3], [3, 0]],
	)
	ground.solids.assign(solids.map(func(rect: Rect2) -> Rect2: return at * rect))
	return ground


## Move vehicle `id` out of the way.
static func clear_off(t: TestContext, at: Transform2D, id: StringName) -> void:
	await park(t, at, id, AWAY[id], 0.0)


## Stand vehicle `id` with its middle at `local` of the road's frame, its front turned `turn` (rad)
## from along the road, and wait until it is there.
static func park(
	t: TestContext,
	at: Transform2D,
	id: StringName,
	local: Vector2,
	turn: float,
) -> Node2D:
	var vehicle := t.vehicle(id) as Node2D
	vehicle.linear_velocity = Vector2.ZERO
	vehicle.angular_velocity = 0.0
	await VehicleRide.move_vehicle(t, vehicle, at * local, at.get_rotation() + turn)
	return vehicle


## Civilian `id` walking the ring's side along the road from `x`, toward +x.
static func send(
	t: TestContext,
	at: Transform2D,
	id: StringName,
	ground: CivilianGround,
	x: float,
) -> Node2D:
	var civ := Ground.put(t, id, ground, at * Vector2(x, 17), 1)
	t.controller(id, &"head_for").head_for(0, 1)
	return civ


## Watch `civ` until `done` (at most `seconds`): `{ done, far, low, west, near, moved }`: the most
## and the least it stood across the ground, the farthest it went back along it from where it got
## to, the nearest it came to a vehicle and the most one was moved.
static func watch(
	t: TestContext,
	at: Transform2D,
	civ: Node2D,
	done: Callable,
	seconds: float,
) -> Dictionary:
	var seen := { "done": false, "far": -INF, "low": INF, "west": 0.0, "near": INF, "moved": 0.0 }
	var vehicles := AWAY.keys().map(t.vehicle).filter(func(v: Node) -> bool: return v != null)
	var from := vehicles.map(func(v: Node2D) -> Vector2: return v.global_position)
	var best := [Ground.local(at, civ).x]
	var look := func() -> bool:
		var local := Ground.local(at, civ)
		seen["far"] = maxf(seen["far"], local.y)
		seen["low"] = minf(seen["low"], local.y)
		best[0] = maxf(best[0], local.x)
		seen["west"] = maxf(seen["west"], best[0] - local.x)
		for i in vehicles.size():
			var v: Node2D = vehicles[i]
			seen["near"] = minf(seen["near"], _gap(v, civ.global_position))
			seen["moved"] = maxf(seen["moved"], v.global_position.distance_to(from[i]))
		return done.call(local)
	seen["done"] = await t.until(look, seconds)
	return seen


## How far (px) `point` is from the outline of `vehicle`, 0 within it.
static func _gap(vehicle: Node2D, point: Vector2) -> float:
	var hull := Bays.hull(vehicle)
	if Geometry2D.is_point_in_polygon(point, hull):
		return 0.0
	var out := INF
	for i in hull.size():
		var near := Geometry2D.get_closest_point_to_segment(
			point, hull[i], hull[(i + 1) % hull.size()])
		out = minf(out, near.distance_to(point))
	return out
