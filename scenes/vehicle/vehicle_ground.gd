class_name VehicleGround
extends RefCounted
## Vehicles domain: what a vehicle's wheels stand on (`docs/vehicles.md` V10), its suspension's
## `footing`.
##
## **A floor** is what stands in the twin space and is no solid body of the sim
## (`TwinSpace.BODIES`): a floor's slab. A wall, a piece, a standing or leaning door or a vehicle
## under a wheel is passed over, and a character is on a layer the ray does not ask. Where no slab
## is, the twin space's ground plane carries the wheel.
##
## **A fallen door's leaf** lying flat raises a wheel over the floor under it (`rise_on_floor`) by
## how high it stands there, at most `VehicleSuspensionConfig.bump_cap`: propped on a kerb it stands
## higher than it is thick. It shares `TWIN_WALKOVER` with flat items, which are passed over: a leaf
## is told by the door contract (interface 24: a body in the group `doors` that `is_down`).
##
## **A dead body** adds its thickness to the floor under it too (the Character's
## `anatomy.lie_height`, interface 19), capped the same; a leaf there wins over it. It is read,
## never moved. The dead are found once a physics frame for every vehicle (`_dead`), and each
## keeps those near it (`look_round`).

## Every dead character, each `[character, the middle of where it lies]`, and the physics frame
## they were found on: one walk of the group for all the vehicles (`_dead`).
static var _lying: Array = []
static var _lying_frame := -1

## How far (px, capped) a fallen leaf stands over the floor where the last `floor_under` looked; 0
## where none lies.
var _leaf_rise := 0.0
## The dead bodies near the vehicle, of `_lying`.
var _bodies: Array = []
var _ray := PhysicsRayQueryParameters3D.new()


## Find the dead bodies within `reach` px (and a body's own length) of the plan point `centre`, for
## the `body_under` calls that follow. `tree` is the vehicle's.
func look_round(tree: SceneTree, centre: Vector2, reach: float) -> void:
	_bodies.clear()
	var near := reach + VehicleSuspensionConfig.bump_reach
	for found: Array in _dead(tree):
		if is_instance_valid(found[0]) and centre.distance_squared_to(found[1]) <= near * near:
			_bodies.append(found)


## How far (px) what lies on the floor at `at` raises a wheel: the fallen leaf the last
## `floor_under` met there, else the dead (`_body_under`); 0 with neither.
func rise_on_floor(at: Vector2, soft: float) -> float:
	return _leaf_rise if _leaf_rise > 0.0 else _body_under(at, soft)


## How thick (px, capped) the dead bodies found lie at the plan point `at`, their sides eased over
## `soft` px so that a wheel rolls up and off them; 0 where none lies.
func _body_under(at: Vector2, soft: float) -> float:
	var most := 0.0
	var span := VehicleSuspensionConfig.bump_reach
	for found: Array in _bodies:
		if at.distance_squared_to(found[1]) <= span * span:
			most = maxf(most, found[0].anatomy.lie_height(at, soft))
	return minf(most, VehicleSuspensionConfig.bump_cap)


## `_lying` of this physics frame, walked for on its first ask.
static func _dead(tree: SceneTree) -> Array:
	var frame := Engine.get_physics_frames()
	if frame == _lying_frame:
		return _lying
	_lying_frame = frame
	_lying.clear()
	for character in tree.get_nodes_in_group(&"characters"):
		if character.health.is_dead:
			_lying.append([character, character.health.blood_origin()])
	return _lying


## The floor's height (px) under plan point `at` of a wheel standing at `height` px: the slab felt
## from above it down to `feel_below`, else the ground plane, `-INF` with neither. A fallen leaf
## met on the way is kept for `rise_on_floor`.
func floor_under(space: PhysicsDirectSpaceState3D, at: Vector2, height: float) -> float:
	var leaf := -INF
	_ray.from = PlanSpace.lift(at, height + VehicleSuspensionConfig.feel_above)
	_ray.to = PlanSpace.lift(at, height - VehicleSuspensionConfig.feel_below)
	_ray.collision_mask = PhysicsLayers.TWIN_WORLD | PhysicsLayers.TWIN_WALKOVER
	_ray.exclude = []
	var hit := space.intersect_ray(_ray)
	while not hit.is_empty():
		var collider: CollisionObject3D = hit["collider"]
		var owner := TwinSpace.owner_of(collider)
		if collider.collision_layer & PhysicsLayers.TWIN_WALKOVER != 0:
			if owner != null and owner.is_in_group(&"doors") and owner.is_down():
				leaf = maxf(leaf, PlanSpace.height_of(hit["position"]))
		elif owner == null or not owner.is_in_group(TwinSpace.BODIES):
			return _floor_at(PlanSpace.height_of(hit["position"]), leaf)
		# what lies on the floor, or a solid body, under the wheel: look past it for the floor
		_ray.exclude += [hit["rid"]]
		hit = space.intersect_ray(_ray)
	_ray.collision_mask = PhysicsLayers.TWIN_GROUND
	hit = space.intersect_ray(_ray)
	return _floor_at(PlanSpace.height_of(hit["position"]) if not hit.is_empty() else -INF, leaf)


## `floor_at`, keeping how far the leaf whose top is at `leaf` (`-INF`: none) stands over it.
func _floor_at(floor_at: float, leaf: float) -> float:
	_leaf_rise = 0.0
	if floor_at != -INF:
		_leaf_rise = clampf(leaf - floor_at, 0.0, VehicleSuspensionConfig.bump_cap)
	return floor_at
