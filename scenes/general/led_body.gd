class_name LedBody
extends RigidBody3D
## General domain, the base of a free 3D body that leads its 2D footprint in the twin space
## (`TwinSpace.leader_of`, interface 29): a piece of furniture, a fallen door's leaf, an item, a
## vehicle. The body is the truth of where the thing is; the twin space writes the plan handle from
## it. A mover reaches it through this base (a shove, a velocity read), never by name. A kind
## overrides every function here but `twin_update`; calling one it did not is an error.


## The twin space's hand-over: this body takes the plan handle `footprint`'s place as the truth.
func take_over(_footprint: Node2D) -> void:
	push_error("LedBody.take_over is not overridden by %s" % self)


## Shove the body: `impulse` (plan space, as `apply_impulse`'s) at the point `at` px from its
## origin (world orientation; zero is the origin), `height` px above the floor (a negative height is
## its centre of mass).
func push(_impulse: Vector2, _at: Vector2 = Vector2.ZERO, _height: float = -1.0) -> void:
	push_error("LedBody.push is not overridden by %s" % self)


## The body's velocity in plan space (px/s), as the physics server has it now, shoves given this
## frame included.
func plan_velocity() -> Vector2:
	push_error("LedBody.plan_velocity is not overridden by %s" % self)
	return Vector2.ZERO


## How fast it turns about up (rad/s, a 2D body's sign: clockwise on the y-down plan is positive).
func plan_spin() -> float:
	push_error("LedBody.plan_spin is not overridden by %s" % self)
	return 0.0


## How much one unit of impulse turns the body about up (the inverse of its moment of inertia about
## up, as the engine has it): 0 for a body not in the world yet.
func inverse_yaw_inertia() -> float:
	push_error("LedBody.inverse_yaw_inertia is not overridden by %s" % self)
	return 0.0


## How high (px) its centre of mass is above the floor now.
func centre_height() -> float:
	push_error("LedBody.centre_height is not overridden by %s" % self)
	return 0.0


## The twin space's hook, run when this body's pose is written to the plan handle `footprint` or
## a script's move of that handle is adopted: nothing here.
func twin_update(_footprint: Node2D) -> void:
	pass
