extends Node2D
## Vehicles domain: a drivable vehicle (a car or a van, `kind`, tuned by its `VehicleConfig.kinds`
## row). The control layer. Its truth is a free 3D body on its suspension (`VehicleBody`, in the
## twin space, interface 29: `TwinSpace.leader_of`), which the physics engine moves and collides,
## driven by this vehicle's `drive`, the bicycle model (vehicle_drive.gd), inside the body's
## `_integrate_forces` from the drive intent its driver hands on. This node is the plan handle, a
## plain `Node2D` in the groups `vehicles` and `TwinSpace.BODIES` (no 2D shape, no 2D layer) that
## the twin space writes from the 3D body each frame, so everything that reads where a vehicle is
## reads it here; its `linear_velocity`, `angular_velocity` and `sleeping` are a rigid body's reads
## and writes, answered by the 3D body (`mass` is its kind row's). Its `cabin`
## (vehicle_cabin.gd) holds its doors (vehicle_door.gd) and seats, and the rides of the characters
## getting in and out (vehicle_boarding.gd, stepped by each character's CharacterVehicleUse); its
## `passage` (vehicle_passage.gd) says whether a checkpoint's unseen line stops it. The 3D mirror
## shows it (`VehicleMeshRig`, `art/`).
## Vehicles are found by the group `vehicles`.
##
## The drivable contract (interface 19): `doors()`, `seats()`, `driver()`, `board(character, door)`,
## `exit(character)`, `drive_input(...)`, and the reads `speed()`, `engine_state()`, `slip()`,
## `wheel_angle()`, `brake_lights()`, `view_zoom_out()`.
## It is also hittable like furniture (`get_surface` / `take_hit`: a dent kept in its own marks
## through Physics' `Deformation`, debris and a shove; `take_blast` for a grenade's burst) and
## pushable (`apply_impulse(v, at)` / `get_mass()`; `Knockback.push` is what shoves it, through the
## 3D body). Its contacts post crashes, and a character it strikes (directly, or through a piece of
## furniture pressed against it) is knocked back and hurt by the closing speed, the vehicle losing
## only the momentum the character and what it is pressed against take. A piece of furniture it
## meets is a free 3D body too: the two are solved by the physics engine. The `vehicle`, `engine`
## and `skid` EventBus topics are posted by its parts (`vehicle_events.gd`).
##
## **At rest** (its 3D body asleep, the engine off, no door moving) it does nothing each frame: its
## physics processing is off. Whatever wakes it switches it on again: any wake of the 3D body (a
## hit, a blast, a shove, a contact: `VehicleBody._integrate_forces`), a door set moving
## (`VehicleDoor`) and a character boarding (`VehicleCabin`). `still_for()` reads the same whether
## it works or not.

## It has come to rest: its per-frame work has just been switched off (**At rest** above).
signal rested

const VehicleDrive = preload("res://scenes/vehicle/vehicle_drive.gd")
const VehicleBoarding = preload("res://scenes/vehicle/vehicle_boarding.gd")
const VehicleRest = preload("res://scenes/vehicle/vehicle_rest.gd")

## Which `VehicleConfig.kinds` row this is.
@export var kind: StringName = &"car"
## The body's paint.
@export var color: Color = Color(0.62, 0.13, 0.12)

## Its kind's `VehicleConfig.kinds` row.
var row: Dictionary
## The driving model (`VehicleDrive`), stepped in `_integrate_forces`: the drive intent, the engine
## and the skids.
var drive := VehicleDrive.new(self)
## Its doors and seats and the rides through them (`VehicleCabin`), built in `_ready` from its row.
var cabin: VehicleCabin
## Whether a checkpoint's unseen line is solid to it (`VehiclePassage`), built in `_ready`.
var passage: VehiclePassage
## The dents, oldest first (`Deformation.new_impact`, local space).
var _marks: Array = []
## Its contacts: the crashes, and the characters and furniture it strikes (`VehicleContacts`).
var contacts := VehicleContacts.new(self)
## Its mass (kg-ish: the kind's row).
var mass := 1.0
## Whether it stands, and since when (`VehicleRest`), told by its 3D body.
var rest := VehicleRest.new()
## The engine runs: the body may not sleep (the wheels and revs follow the driver even at rest).
var can_sleep := true:
	set(value):
		can_sleep = value
		var lead := TwinSpace.leader_of(self)
		if lead != null:
			lead.can_sleep = value
## Its velocity in plan space (px/s): the 3D body's, zero before the twin space has built that. A
## write sets it (and wakes the body).
var linear_velocity: Vector2:
	get:
		var lead := _lead()
		return lead.plan_velocity() if lead != null else Vector2.ZERO
	set(value):
		var lead := _lead()
		if lead != null:
			lead.set_plan_velocity(value)
## How fast it turns about up (rad/s, clockwise on the plan positive). A write sets it.
var angular_velocity: float:
	get:
		var lead := _lead()
		return lead.plan_spin() if lead != null else 0.0
	set(value):
		var lead := _lead()
		if lead != null:
			lead.set_plan_spin(value)
## Whether the body is asleep (a parked vehicle is). A write to false wakes it.
var sleeping: bool:
	get:
		var lead := _lead()
		return lead.sleeping if lead != null else true
	set(value):
		var lead := _lead()
		if lead == null:
			return
		if value:
			lead.sleeping = true
		else:
			lead.wake()


func _enter_tree() -> void:
	# a plan handle the twin space twins (and the game finds bodies by)
	add_to_group(TwinSpace.BODIES)
	add_to_group(TwinSpace.HARD)


func _ready() -> void:
	row = VehicleConfig.kinds[kind]
	add_to_group(&"vehicles")
	# Before the characters each frame: a character struck at the last step is shoved before it
	# moves, so it moves off in this frame and is not met where it stood by the next step.
	process_physics_priority = -1
	mass = row["mass"]
	cabin = VehicleCabin.new(self, row)
	passage = VehiclePassage.new(self)


func _physics_process(delta: float) -> void:
	cabin.update(delta)
	passage.refresh()
	contacts.read()
	contacts.apply()
	drive.update_skid()
	# A vehicle under way is not remembered by the player's view; one parked is.
	ViewLayers.set_moving(self, speed() > VehicleDriveConfig.stop_speed)
	if _at_rest():
		set_physics_process(false)
		rested.emit()


## Its mass, as the pushable contract reads it.
func get_mass() -> float:
	return mass


## The pushable contract's own shove, a no-op: `Knockback.push` shoves the 3D body and calls this
## only on a vehicle with no 3D body yet. Pushers tell a pushable by it.
func apply_impulse(_impulse: Vector2, _at: Vector2 = Vector2.ZERO) -> void:
	pass


# --- The drivable contract (interface 19) ------------------------------------------------


## The doors, world space: `[{ id, kind, seat, handle, open, hinge, angle, offset }]` (`open` 0..1,
## `angle` how far a swing or rear door is turned, `offset` how far a sliding door has rolled).
func doors() -> Array:
	return cabin.door_list().map(func(d): return d.info(self))


## The seats: `[{ id, occupant }]`, the occupant the character holding it (boarding, seated or
## getting out) or null.
func seats() -> Array:
	var out := []
	for id in cabin.seat_ids():
		out.append({ "id": id, "occupant": cabin.occupant(id) })
	return out


## Who holds the driver's seat (null when nobody).
func driver() -> Node:
	return cabin.occupant(&"driver")


## Whether `character` could board by door `door_id` now: the vehicle moves slower than
## `board_max_speed`, the character is not riding, the seat behind the door is free, the door's
## swing (and the stand point beside it) is clear and, for a fighter, the vehicle is neither on a
## checkpoint's unseen line nor past it. Changes nothing.
func can_board(character: Node2D, door_id: StringName) -> bool:
	var by := cabin.door(door_id)
	return (by != null
			and speed() < VehicleBoardingConfig.board_max_speed
			and cabin.ride_of(character) == null
			and cabin.is_free(by.seat)
			and passage.admits(character)
			and by.is_clear(self, character, character.radius))


## Start `character` boarding by door `door_id`: it walks to the door, which opens, and gets in to
## the seat behind it. Returns the ride for its CharacterVehicleUse to step, or null when that door
## cannot be used now (`can_board`).
func board(character: Node2D, door_id: StringName) -> RefCounted:
	if not can_board(character, door_id):
		return null
	var ride := cabin.take_seat(character, cabin.door(door_id))
	contacts.share_space(character, true)
	return ride


## `character`, seated, asks to get out (it brakes or waits for the vehicle to slow first; with no
## clear door it stays in). False when it is not seated here.
func exit(character: Node2D) -> bool:
	var ride: VehicleBoarding = cabin.ride_of(character)
	if ride == null or not ride.is_seated():
		return false
	ride.request_exit()
	return true


## The drive intent from `character`'s keys: `throttle` (1 = W, -1 = S: brake, then reverse),
## `steer` (1 = right, relative to the vehicle) and `handbrake`. Only the driver drives.
func drive_input(character: Node2D, throttle: float, steer: float, handbrake: bool) -> void:
	if driver() != character or not drive.running:
		return
	drive.intent = { "throttle": throttle, "steer": steer, "handbrake": handbrake, "brake": false }
	if throttle != 0.0 or steer != 0.0:
		sleeping = false


## How fast it moves (px/s, unsigned).
func speed() -> float:
	return linear_velocity.length()


## How long it has stood still (game s): 0 while it is under way (`VehicleRest`), INF for one that
## has never moved (one placed at rest has stood still from the start).
func still_for() -> float:
	rest.note(speed(), global_position)
	return rest.still_for()


## The engine: `{ running, rpm, load }` (revs 0..1 of the redline with a gear-like rise and drop,
## load the throttle).
func engine_state() -> Dictionary:
	return { "running": drive.running, "rpm": drive.rpm, "load": drive.engine_load }


## How much it slides: 0 while the tyres grip, rising with the slide.
func slip() -> float:
	return drive.slip


## The front wheels' steering angle (rad, + = to the right), as they are drawn.
func wheel_angle() -> float:
	return drive.wheel_angle


## True while braking (the brake lights show).
func brake_lights() -> bool:
	return drive.braking


## How far a camera following someone aboard zooms out (V8): `VehicleDriveConfig.zoom_out` at the
## top speed, in proportion below it, none at rest.
func view_zoom_out() -> float:
	return VehicleDriveConfig.zoom_out * clampf(speed() / float(row["top_speed"]), 0.0, 1.0)


# --- Hittable contract (interface 3) -----------------------------------------------------


## A metal body, hard to shoot through.
func get_surface() -> Dictionary:
	return {
		"penetration": row["penetration"],
		"material": row["material"],
		"color": color,
	}


## A hit dents the body where it struck, throws debris and shoves it at the contact point. A vehicle
## is never destroyed.
func take_hit(hit: HitInfo) -> void:
	Knockback.push(self, Physics.impact_impulse(hit), hit.position - global_position, hit.height)
	_dent(hit)
	Physics.spawn_debris(get_parent(), hit, get_surface())


## A grenade's burst on the body: its strike (a dent and debris), then its shove, capped by its
## mass, at the burst's height (`BlastHit.strike_and_shove`).
func take_blast(hit: BlastHit) -> void:
	hit.strike_and_shove(self)


## The dents (`Deformation.new_impact` impacts, local), for the 3D body.
func hit_marks() -> Array:
	return _marks


# --- Vehicles-internal: what a ride and the 3D body use ----------------------------------


# --- Helpers -----------------------------------------------------------------------------


## Whether nothing of it changes from frame to frame: its 3D body asleep, the engine off and no
## door moving.
func _at_rest() -> bool:
	var lead := _lead()
	return lead != null and lead.sleeping and not drive.running and not cabin.doors_moving()


## Keep a mark where `hit` struck, in the vehicle's frame, so it rides along as the vehicle moves.
func _dent(hit: HitInfo) -> void:
	var xf := global_transform.affine_inverse()
	var local_pos := xf * hit.position
	var inward := xf.basis_xform(-hit.normal).normalized()  # into the surface
	if inward.length() < 0.01:
		inward = -local_pos.normalized() if local_pos.length() > 0.01 else Vector2.DOWN
	var limits := DentLimits.new()
	limits.max_depth = VehicleCollisionConfig.dent_max_depth
	limits.allow_chunks = false
	limits.rng = WorldRng.of(self)
	var impact := Deformation.new_impact(local_pos, inward, hit.damage, hit.blood, limits)
	Deformation.push_impact(_marks, impact, VehicleCollisionConfig.dent_max_impacts)


## The 3D body that leads this vehicle (`TwinSpace.leader_of`), or null before the twin space has
## built it.
func _lead() -> VehicleBody:
	return TwinSpace.leader_of(self) as VehicleBody
