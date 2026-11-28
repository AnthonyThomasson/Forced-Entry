class_name Knockback
## Physics System: the shove of the "pushable" contract (interface 5), statics only. The contract
## is `apply_impulse(v, at)` / `get_mass()` on the body, but a body whose truth is a free 3D body
## (`TwinSpace.leader_of`, interface 29: furniture, a vehicle, a fallen door) is shoved through that
## body, at the point's real height, so every pusher goes through `push`: it answers to the 3D body
## when there is one and to the body's own `apply_impulse` otherwise (a piece or vehicle with no 3D
## body: a no-op). The engine integrates motion, collisions, pivoting and settling in 3D. All tuning
## is PhysicsImpactConfig.


## The mass a body of catalogue `weight` has: floored so featherweight decor still reacts.
static func mass_of(weight: float) -> float:
	return maxf(weight, 0.5)


## Shove `body` by `impulse` (plan space) at `at` px from its origin (world orientation; zero is the
## origin) `height` px above the floor (-1: no height known, the body's centre): the one way every
## pusher of the contract (interface 5) shoves one. A body led by a free 3D body is shoved through
## it, in 3D; anything else through its own `apply_impulse(impulse, at)`.
static func push(
	body: Object,
	impulse: Vector2,
	at: Vector2 = Vector2.ZERO,
	height: float = -1.0,
) -> void:
	var lead := TwinSpace.leader_of(body)
	if lead != null:
		lead.call(&"push", impulse, at, height)
	else:
		body.call(&"apply_impulse", impulse, at)
