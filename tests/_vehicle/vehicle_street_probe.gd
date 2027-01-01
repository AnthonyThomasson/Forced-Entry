extends RefCounted
## The street a vehicle's suspension is tested on (ticket #360, `docs/vehicles.md` V13; not a
## test): slabs of `GeneralCatalog.STREET` laid at run time (the road a kerb below the pavement) and
## what a vehicle's 3D body does over them. `const Street :=
## preload("res://tests/_vehicle/vehicle_street_probe.gd")`. The numbers are the spec's, not the
## code's.

## The kerb (px): the road lies this far below the pavement, whose top is height 0.
const KERB := 3.0
const ROAD := -KERB
const PAVEMENT := 0.0
## Where each kind's wheels are (px, from its middle: front and rear along it, half across it).
const AXLES := { &"car": Vector2(70.0, -66.0), &"van": Vector2(85.0, -80.0) }
const HALF_TRACK := { &"car": 50.0, &"van": 57.0 }
## Each kind's outline (half its length and width, and its corner chamfer, px).
const OUTLINE := { &"car": [Vector2(110.0, 55.0), 14.0], &"van": [Vector2(130.0, 62.5), 10.0] }
## Coasting, rolling resistance slows either kind by this (px/s²).
const ROLLING := 25.0


## Lay one slab of the street (`asphalt` or `sidewalk`) over `rect` in the test world.
static func lay(t: TestContext, rect: Rect2, floor_key: String, floor_name: String) -> void:
	var definition: Dictionary = GeneralCatalog.STREET[floor_key].duplicate(true)
	FloorFactory.spawn(rect, definition, floor_name, t.world)


## Put a floor `depth` px below the ground over `rect`: a wheel standing over it finds no ground
## within its reach and hangs, where the ground round it still carries the others.
static func dig(t: TestContext, rect: Rect2, depth: float) -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.TWIN_WORLD
	floor_body.collision_mask = 0
	floor_body.add_child(TwinShapes.box(rect, Transform2D.IDENTITY, -depth - 2.0, -depth))
	t.world.twin_space().add_child(floor_body)
	return floor_body


## Stand a floor `rise` px over the ground on `rect` of the test world, as a kerb's upper side, and
## return it (free it to take it away).
static func raise(t: TestContext, rect: Rect2, rise: float) -> Node:
	return dig(t, rect, -rise)


## The corners of a `kind`'s outline, in its own frame.
static func outline(kind: StringName) -> PackedVector2Array:
	var half: Vector2 = OUTLINE[kind][0]
	var corner: float = OUTLINE[kind][1]
	var out := PackedVector2Array()
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			out.append(Vector2(half.x - corner, half.y) * Vector2(x, y))
			out.append(Vector2(half.x, half.y - corner) * Vector2(x, y))
	return out


## The four wheel points of a `kind` turned by `heading` (rad) about its middle.
static func wheels(kind: StringName, heading: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var axles: Vector2 = AXLES[kind]
	for x: float in [axles.x, axles.y]:
		for side: float in [-1.0, 1.0]:
			out.append(Vector2(x, side * float(HALF_TRACK[kind])).rotated(heading))
	return out


## How far along x its leading (`front`) or trailing wheel is from its middle, turned by `heading`.
static func reach(kind: StringName, heading: float, front: bool) -> float:
	var best := -INF
	for wheel in wheels(kind, heading):
		best = maxf(best, wheel.x if front else -wheel.x)
	return best if front else -best


## How far along x the leading point of a `kind`'s outline is from its middle, turned by `heading`.
static func nose(kind: StringName, heading: float) -> float:
	var best := -INF
	for point in outline(kind):
		best = maxf(best, point.rotated(heading).x)
	return best


## How high (px) the vehicle's 3D body stands.
static func height(v: Node) -> float:
	return TwinSpace.leader_of(v).global_position.y / RenderConfig.unit


## How far (rad) its 3D body leans from upright, whichever way.
static func tilt(v: Node) -> float:
	var up := TwinSpace.leader_of(v).global_transform.basis.y.normalized()
	return up.angle_to(Vector3.UP)


## How far (rad) its nose is above the level (negative: nose down).
static func pitch(v: Node) -> float:
	var forward := TwinSpace.leader_of(v).global_transform.basis.x.normalized()
	return asin(clampf(forward.y, -1.0, 1.0))


## How far (rad) its right side is below the level (positive: leaning right).
static func roll(v: Node) -> float:
	var right := TwinSpace.leader_of(v).global_transform.basis.z.normalized()
	return asin(clampf(-right.y, -1.0, 1.0))


## Whether its 3D body sleeps.
static func asleep(v: Node) -> bool:
	return TwinSpace.leader_of(v).sleeping


## Whether the vehicle's 3D hull is in none of the floors under it (its own collision shape, moved
## `lower` px further down, meets no floor slab).
static func clear_of_floors(t: TestContext, v: Node, lower := 0.0) -> bool:
	var lead := TwinSpace.leader_of(v)
	var hull := lead.get_child(0) as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull.shape
	query.transform = lead.global_transform * hull.transform
	query.transform.origin.y -= lower * RenderConfig.unit
	query.collision_mask = PhysicsLayers.TWIN_WORLD
	query.margin = 0.0
	query.exclude = [lead.get_rid()]
	for found: Dictionary in t.world.twin_space().space().intersect_shape(query, 32):
		var body := TwinSpace.owner_of(found["collider"])
		if body == null or not body.is_in_group(TwinSpace.BODIES):
			return false
	return true


## The vehicle's suspension as its 3D body carries it (null with none).
static func suspension(v: Node) -> Object:
	return TwinSpace.leader_of(v).get(&"suspension")


## The floor height (px) under each of the vehicle's wheels by the spec: the pavement where the
## `on_pavement` rule says so of the wheel's plan point, else the road.
static func floors_under(v: Node2D, on_pavement: Callable) -> Array:
	return wheels(v.get("kind"), v.global_rotation).map(
		func(wheel): return PAVEMENT if on_pavement.call(v.global_position + wheel) else ROAD
	)
