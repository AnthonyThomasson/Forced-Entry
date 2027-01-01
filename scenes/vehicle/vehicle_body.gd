class_name VehicleBody
extends LedBody
## Vehicles domain, the 3D body of a vehicle (D13,
## `docs/adr/0014-twin-staging-and-plan-space.md`): a `RigidBody3D` in the twin space (`TwinSpace`,
## interface 29), held off the ground by its wheels' suspension (`VehicleSuspension`), which it
## rides, rolls and pitches on under gravity, never past the tilt cap, shaped from the vehicle's
## real body (`VehicleTwins`: the outline up to the belt, its underside off the floor, the cabin on
## up to the roof). It is the vehicle's truth: the driving
## model (`VehicleDrive`) steps in its `_integrate_forces`, in plan space as it always did (the same
## bicycle, the same numbers), and the 2D body (`Vehicle`, a plain `Node2D` plan handle) follows it,
## written from it each frame by the twin space (`TwinSpace.leader_of`), so the doors, the seats and
## the ride go on reading the handle's transform.
##
## What it meets, Jolt solves: a wall, a free piece of furniture (two free bodies: the piece is
## pushed on, and the bumper's blow on it, `VehicleContacts`, tips a tall thin one over where a low
## heavy one only slides), another vehicle. A character it does not collide with in 3D: it is never
## stopped dead by one (`docs/vehicles.md` V6); what a character is struck by, the momentum it
## takes, the harm and the crashes are judged outside the step by shape queries (`VehicleContacts`),
## never by Jolt's contact events, which arrive in a different count and order run to run.

## Its wheels' suspension, which holds it off the ground: whether each wheel touches it and how
## high it is there (null for a body of no vehicle).
var suspension: VehicleSuspension
## The 2D vehicle this is the body of.
var _vehicle: Node2D


## A body for `of` (a `Vehicle`): its mass, inertia, grip and suspension set. The shapes are added
## by the builder (`VehicleTwins`).
func _init(of: Node2D = null) -> void:
	_vehicle = of
	collision_layer = PhysicsLayers.TWIN_VEHICLE
	# not the ground plane: its wheels stand on that, its hull never rests on it
	collision_mask = (
		PhysicsLayers.TWIN_WORLD
		| PhysicsLayers.TWIN_VEHICLE
		| PhysicsLayers.TWIN_BARRIER
	)
	gravity_scale = VehicleCollisionConfig.gravity * RenderConfig.unit / float(
		ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = true
	continuous_cd = PhysicsImpactConfig.body_continuous_cd
	if of == null:
		return
	var row: Dictionary = of.get("row")
	var size: Vector2 = row["size"]
	mass = row["mass"]
	var yaw := mass * (size.x * size.x + size.y * size.y) / 12.0
	inertia = _leaning(row, yaw)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var heights: Dictionary = VehicleMeshConfig.heights[of.get("kind")]
	center_of_mass = Vector3(0.0, float(heights["belt"]) * 0.5 * RenderConfig.unit, 0.0)
	# the tyres hold it on the floor through the drive's own model, not the floor's friction
	var grip := PhysicsMaterial.new()
	grip.friction = 0.0
	grip.bounce = row["bounce"]
	physics_material_override = grip
	suspension = VehicleSuspension.new(row, float(heights["sill"]), self)
	# gravity is applied by the suspension's step, against the springs (`VehicleSuspension`)
	custom_integrator = true


## Once, when the floors built with it stand in the space, a parked vehicle is set down on them:
## on one level (a floor, a road a kerb below where it is built) it is put there, still asleep; on
## ground that differs under its wheels (a kerb across it) it wakes to settle on it.
func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	if suspension == null or not sleeping:
		return
	var level := suspension.level_under(get_world_3d().direct_space_state, global_transform)
	if is_nan(level):
		wake()
	elif level != -INF:
		global_position.y = level * RenderConfig.unit
		force_update_transform()
		sleeping = true  # a move wakes it


## The 2D vehicle this is the body of.
func vehicle() -> Node2D:
	return _vehicle


## Called by the twin space as it takes the vehicle over: the 2D body is the footprint (a
## body only the twin space moves). A parked vehicle is asleep: it costs Jolt nothing (unless the
## ground under its wheels is uneven: `_physics_process`). One whose engine already runs (it was
## started before this body was built) keeps what the 2D vehicle was told: it may not sleep and it
## is awake. A new body is given a checkpoint line's answer here, before its first step
## (`VehiclePassage.refresh`): a vehicle at rest does not work over it.
func take_over(footprint: Node2D) -> void:
	can_sleep = bool(footprint.get("can_sleep"))
	sleeping = can_sleep and not _vehicle.drive.running
	_vehicle.passage.refresh()


## The suspension's step, then the drive's in plan space, the lean its forces at the ground give
## the body, then what the step ended at, for the contacts of the next (`VehicleContacts.remember`).
## The engine calls it only for a body that is awake, so it is also where a vehicle at rest is
## switched on again, before that frame's `_physics_process`, and where the time it last moved is
## kept (`still_for()`).
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	suspension.step(state)
	var driven: Vector2 = _vehicle.drive.step(state, _vehicle.row, suspension.down())
	suspension.lean_by(state, driven)
	_vehicle.contacts.remember(state)
	_vehicle.set_physics_process(true)
	var pace := PlanSpace.plan_of(state.linear_velocity).length()
	_vehicle.rest.note(pace, PlanSpace.plan_of(state.transform.origin))


## Shove the vehicle: `impulse` (plan space, as `apply_impulse`'s) at the point `at` px from its
## origin (world orientation; zero is the origin), `height` px above the floor (a negative height is
## its centre of mass). The plan part turns it (a yaw about up) and moves it; a shove above or
## below the centre of mass rocks it as well, within the tilt cap.
func push(impulse: Vector2, at: Vector2 = Vector2.ZERO, height: float = -1.0) -> void:
	var lift := impulse * RenderConfig.unit
	var offset := Vector3(at.x, 0.0, at.y) * RenderConfig.unit
	var centre := global_transform.basis * center_of_mass
	offset.y = centre.y if height < 0.0 else height * RenderConfig.unit - global_position.y
	apply_impulse(Vector3(lift.x, 0.0, lift.y), offset)
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	if state != null:
		suspension.hold_upright(state, 1.0 / Engine.physics_ticks_per_second)


## The vehicle's velocity in plan space (px/s), as the physics server has it now, shoves given this
## frame included.
func plan_velocity() -> Vector2:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	return PlanSpace.plan_of(state.linear_velocity if state != null else linear_velocity)


## Wake the body now. A body woken by a script (not by a contact) is not reported as woken by the
## engine, so the twin space, which follows a sleeping body only until it sleeps, is told here.
func wake() -> void:
	if sleeping:
		sleeping = false
		sleeping_state_changed.emit()


## Set the velocity in plan space (px/s), keeping the vertical part: the floor holds it up.
func set_plan_velocity(velocity: Vector2) -> void:
	linear_velocity = Vector3(velocity.x, linear_velocity.y, velocity.y) * RenderConfig.unit
	wake()


## How fast it turns about up (rad/s, a 2D body's sign: clockwise on the y-down plan is positive).
func plan_spin() -> float:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	return -(state.angular_velocity.y if state != null else angular_velocity.y)


## Set the turn about up (rad/s, a 2D body's sign), its roll and pitch left as they are.
func set_plan_spin(spin: float) -> void:
	angular_velocity = Vector3(angular_velocity.x, -spin, angular_velocity.z)
	wake()


## How much one unit of impulse turns the vehicle about up (the inverse of its moment of inertia
## about up, as the engine has it): 0 for a body not in the world yet.
func inverse_yaw_inertia() -> float:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	return state.inverse_inertia_tensor.y.y if state != null else 0.0


## How high (px) its centre of mass is above the floor now.
func centre_height() -> float:
	return (global_transform * center_of_mass).y / RenderConfig.unit


## The inertia about the body's own axes of a vehicle of kind row `row` whose yaw inertia is `yaw`:
## roll (about its length) and pitch (about its width) such that each sways on the springs at the
## frequency it heaves at.
func _leaning(row: Dictionary, yaw: float) -> Vector3:
	var half_track := absf(VehicleConfig.wheels_of(row)[0].y)
	var front: float = row["axle_front"]
	var rear: float = -float(row["axle_rear"])
	return Vector3(mass * half_track * half_track, yaw, mass * front * rear)
