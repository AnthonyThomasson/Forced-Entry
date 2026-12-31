extends RefCounted
## What a vehicle's wheels bump over (ticket #360, `docs/vehicles.md` V13; not a test): real dead
## bodies and real fallen doors, and what the wheels felt. `const Bumps :=
## preload("res://tests/_vehicle/vehicle_bump_probe.gd")`. The numbers are the spec's.

const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The most a wheel is raised by what lies under it (px).
const CAP := 6.0
## The doorway a fallen door is spawned from (px).
const DOORWAY := 76.0


## Kill `actors`, wait until every body has come to rest, then lay each with the middle of its trunk
## at its plan point of `targets`. False (with the failed premise) when one does not come to rest.
static func lay_dead(t: TestContext, actors: Array, targets: Array) -> bool:
	for i in actors.size():
		(actors[i] as Node2D).global_position = targets[i]
	await t.frames(3)
	for actor: Node2D in actors:
		actor.health.take_damage(10_000.0)
	var settled := func() -> bool:
		return actors.all(func(a): return a.anatomy.ragdoll.is_settled())
	if not t.require(await t.until(settled, 8.0), "premise: the bodies come to rest"):
		return false
	for i in actors.size():
		var actor := actors[i] as Node2D
		actor.global_position += (targets[i] as Vector2) - actor.health.blood_origin()
	await t.frames(3)
	return true


## A real house door standing in a doorway at `at`, its wall running along y: knocked down (give it
## a frame first), its leaf falls toward +x.
static func hang_door(t: TestContext, at: Vector2, door_name: String) -> Door:
	var opening := {
		"pos": at, "hinge": at - Vector2(0, DOORWAY * 0.5), "swing_into": Vector2.RIGHT,
		"name": door_name,
	}
	return DoorFactory.spawn(opening, WorldGen.door_definition("solid", "plank"), t.world)


## Whether the fallen `door`'s leaf lies flat on the floor, to be walked over.
static func lies_flat(door: Door) -> bool:
	var leaf := TwinSpace.twin_for(door) as CollisionObject3D
	return door.is_down() and leaf.collision_layer == PhysicsLayers.TWIN_WALKOVER


## Every point of a dead `actor`'s body, in the world: where it lies.
static func lie(actor: Node2D) -> Array:
	var ragdoll: Object = actor.anatomy.ragdoll
	var count: int = ragdoll.get("body").point_count()
	return range(count).map(func(i): return [actor.global_position, ragdoll.point(i)])


## The height (px) of what each of the vehicle's wheels felt at the last step.
static func felt(v: Node) -> Array:
	return Array(Street.suspension(v).get(&"ground"))
