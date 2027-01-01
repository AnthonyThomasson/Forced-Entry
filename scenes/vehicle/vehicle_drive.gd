extends RefCounted
## Vehicles domain: the driving model, a bicycle. Stepped by the vehicle inside `_integrate_forces`,
## it turns the drive intent into the rigid body's velocities for the next physics step (the engine
## then moves the body and resolves its collisions):
##  - the steering eases toward the input; full lock is the kind's `steer_angle` while slow, and at
##    speed the angle whose turn asks the front tyres for `steer_demand` of the sideways grip they
##    hold, so full lock at any speed turns as hard as the tyres allow and no harder;
##  - the engine pushes along the front, tapering to just what holds the top speed against rolling
##    resistance and air drag, so full throttle settles at the top speed (S brakes, then reverses
##    once nearly stopped); rolling resistance and drag slow it, the brakes and handbrake harder,
##    and none of them ever turns it round;
##  - each axle cancels its sideways slip with an impulse up to its grip limit (the handbrake drops
##    the rear's), solved for both axles together, so a turn within the grip goes where the wheels
##    point and pivots about the rear axle, and past it the axle slides. The rear holds more than
##    the front (`grip_rear` over `grip_front`, weighed by where the axles sit), so at the limit the
##    front lets go first and the vehicle runs wide instead of spinning; the handbrake drops the
##    rear's grip and swings the tail out. What is left sliding is `slip`.
## All of it acts only through the wheels on the ground (`VehicleSuspension.down`): each axle's
## grip goes by its own wheels, the engine, the brakes and rolling resistance by the share of all
## four, and a vehicle with no wheel down is left its velocity and spin.
## It also holds what it is driven by: the drive intent its driver hands on through the body
## (`drive_input`, `brake_input`) and whether the engine runs (`start_engine` / `stop_engine`), and
## it posts the skids (`update_skid`). Built once with its body (the vehicle's `drive`), which it
## holds (a node, so no reference cycle) for the events and its sleep.
## All tuning is the kind's `VehicleConfig.kinds` row.

const VehicleEvents = preload("res://scenes/vehicle/vehicle_events.gd")

## The front wheels' steering angle (rad, + = to the right).
var wheel_angle := 0.0
## How far the steering is turned, as a share of full lock (-1..1): it eases toward the input, and
## the wheels turn by it times the lock at the speed (`lock`), so a full turn takes as long at any
## speed.
var steer_share := 0.0
## True while the brakes slow the vehicle (the brake lights).
var braking := false
## The slide amount: what the tyres could not cancel sideways, over the speed (0 while gripping ..
## 1).
var slip := 0.0
## The engine's revs (0..1 of the redline) and load (0..1), for its sound.
var rpm := 0.0
var engine_load := 0.0
## The vehicle it drives.
var vehicle: Node2D
## The drive intent the driver handed on (`{ throttle, steer, handbrake, brake }`: the body's
## `drive_input`, or `brake_input`); zero with nobody at the wheel.
var intent := { "throttle": 0.0, "steer": 0.0, "handbrake": false, "brake": false }
## The engine runs.
var running := false
## A `skid` is under way.
var _skidding := false


func _init(body: Node2D) -> void:
	vehicle = body


## Step the model one physics step on `state` (the 3D body's, in plan space: the floor plan `(x, z)`
## and the turn about up), for a vehicle of `row` driven by its `intent`
## (`brake` holds the brakes to a stop and never reverses), while the engine runs (`running`),
## through the wheels on the ground: `down`, the share of the front (x) and rear (y) axle's. Returns
## what its own driving's forces at the ground did to the velocity (plan px/s²), which leans the
## body: nothing with the engine off, so an empty vehicle shoved about is only rocked by the blow.
func step(state: PhysicsDirectBodyState3D, row: Dictionary, down: Vector2) -> Vector2:
	var dt := state.step
	var fwd := PlanSpace.plan_of(state.transform.basis.x).normalized()
	# square to the front, though a leaning body's own side is not quite square to it on the plan
	var right := Vector2(-fwd.y, fwd.x)
	var velocity := PlanSpace.plan_of(state.linear_velocity)
	var speed := velocity.length()
	var throttle: float = clampf(intent["throttle"], -1.0, 1.0) if running else 0.0
	var tyres := TyreSolve.new()
	tyres.vx = velocity.dot(fwd)
	tyres.vy = velocity.dot(right)
	tyres.w = -state.angular_velocity.y  # a 2D body's sign: clockwise on the y-down plan
	tyres.mass = 1.0 / maxf(state.inverse_mass, 0.0001)
	tyres.inertia = 1.0 / maxf(state.inverse_inertia_tensor.y.y, 0.000001)

	# Steering: the share eased toward the input (full lock in steer_angle / steer_rate s), times
	# the lock at this speed.
	_steer(row, intent["steer"], speed, dt)

	var wheels := (down.x + down.y) * 0.5
	var push := _along_front(row, tyres, throttle, wheels, dt)
	if wheels == 0.0:
		# In the air nothing acts on it: no write, so it keeps its velocity and spin.
		slip = 0.0
		_update_engine(row, tyres.vx, throttle if not braking else 0.0, dt)
		return Vector2.ZERO

	# Sideways: each axle's impulse cancels its slip up to its grip, both solved together.
	tyres.solve(row, wheel_angle, intent["handbrake"], dt, down)
	slip = clampf(tyres.left() / maxf(speed, VehicleDriveConfig.slip_reference_speed), 0.0, 1.0)

	# At rest with nothing pushing, the tyres hold it still.
	if (push == 0.0 and Vector2(tyres.vx, tyres.vy).length() < VehicleDriveConfig.stop_speed
			and absf(tyres.w) < 0.05):
		tyres.vx = 0.0
		tyres.vy = 0.0
		tyres.w = 0.0
	var along := fwd * tyres.vx + right * tyres.vy
	_write(state, along, tyres.w)
	_update_engine(row, tyres.vx, throttle if not braking else 0.0, dt)
	return (along - velocity) / dt if running else Vector2.ZERO


## Give `state` the velocity `along` (plan space, px/s) and the turn `spin` (a 2D body's sign), the
## vertical speed, roll and pitch left to the suspension and gravity. Written only when it changed:
## the physics engine counts a write that changes anything, however little (a rounding), as a push
## and would never let a vehicle at rest go back to sleep.
func _write(state: PhysicsDirectBodyState3D, along: Vector2, spin: float) -> void:
	var moving := Vector3(along.x, state.linear_velocity.y, along.y) * RenderConfig.unit
	if not moving.is_equal_approx(state.linear_velocity):
		state.linear_velocity = moving
	var turning := Vector3(state.angular_velocity.x, -spin, state.angular_velocity.z)
	if not turning.is_equal_approx(state.angular_velocity):
		state.angular_velocity = turning


## Speed `tyres` along the front up by the engine (or reverse) and slow it by the brakes, rolling
## resistance and drag, over `dt` s. All but the drag of the air goes through the wheels, so is
## scaled by `wheels`, the share of the four on the ground; with none nothing changes. Returns the
## push.
func _along_front(
	row: Dictionary, tyres: TyreSolve, throttle: float, wheels: float, dt: float
) -> float:
	var push := _push(row, tyres.mass, tyres.vx, throttle, intent["brake"]) * wheels
	var resist := _resist(row, tyres.vx, throttle) * wheels
	if wheels > 0.0:
		resist += float(row["drag"]) * tyres.vx * tyres.vx
	tyres.vx = move_toward(tyres.vx + push * dt, 0.0, resist * dt)
	return push


## Ease `steer_share` toward the `steer` input (-1..1) at a rate that reaches full lock in
## `steer_angle / steer_rate` s, and turn the wheels by it times the lock at `speed`.
func _steer(row: Dictionary, steer: float, speed: float, dt: float) -> void:
	var rate: float = float(row["steer_rate"]) / float(row["steer_angle"])
	steer_share = move_toward(steer_share, clampf(steer, -1.0, 1.0), rate * dt)
	wheel_angle = steer_share * lock(row, speed)


## The push along the front at `vx` (px/s²): the engine for a `throttle` ahead, reverse for one
## back, none while `hold` holds the brakes or the throttle is against the motion (it brakes then,
## `_resist`).
func _push(row: Dictionary, mass: float, vx: float, throttle: float, hold: bool) -> float:
	var engage := VehicleDriveConfig.reverse_engage_speed
	if hold:
		return 0.0
	if throttle > 0.0 and vx >= -engage:
		return throttle * _engine(row, mass, vx)
	if throttle < 0.0 and vx <= engage:
		return (throttle * float(row["reverse_force"]) / mass
				* maxf(0.0, 1.0 - pow(maxf(-vx, 0.0) / float(row["reverse_speed"]), 3.0)))
	return 0.0


## What the wheels hold the vehicle back with toward a stop at `vx` (px/s², all four down): rolling
## resistance, the brakes while the `intent` holds them or the `throttle` is against the motion, the
## handbrake. Sets `braking` (the brake lights).
func _resist(row: Dictionary, vx: float, throttle: float) -> float:
	var engage := VehicleDriveConfig.reverse_engage_speed
	var resist: float = row["rolling"]
	braking = false
	if intent["brake"]:
		braking = absf(vx) > VehicleDriveConfig.stop_speed
		resist += float(row["brake"])
	elif throttle > 0.0 and vx < -engage:
		braking = true
		resist += float(row["brake"]) * throttle
	elif throttle < 0.0 and vx > engage:
		braking = true
		resist += float(row["brake"]) * -throttle
	if intent["handbrake"]:
		resist += float(row["handbrake_brake"])
	return resist


## Full lock (rad) at `speed`: `steer_angle`, or at speed the angle whose turn (pivoting about the
## rear axle, sideways acceleration speed² x tan(angle) / wheelbase) asks `steer_demand` of the most
## the front axle holds. Turning in steady, the front carries rear-lever / wheelbase of the sideways
## force, so it holds `grip_front` x wheelbase / (2 x rear lever) of acceleration (each axle's limit
## is `grip` x mass / 2).
static func lock(row: Dictionary, speed: float) -> float:
	var full: float = row["steer_angle"]
	var front: float = row["axle_front"]
	var rear: float = -float(row["axle_rear"])
	var base := front + rear
	var holds: float = float(row["grip_front"]) * base / (2.0 * rear)
	var asked: float = float(row["steer_demand"]) * holds * base
	if speed * speed * tan(full) <= asked:
		return full
	return atan(asked / (speed * speed))


## The engine's forward push at `vx` (px/s², full throttle): `engine_force / mass` at rest, eased by
## the cube of the share of the top speed toward the rolling resistance and drag at the top speed,
## which it equals there, so the vehicle settles at `top_speed` whatever its drag; past it, less
## than that, so it slows back.
func _engine(row: Dictionary, mass: float, vx: float) -> float:
	var top: float = row["top_speed"]
	var held_at_top: float = float(row["rolling"]) + float(row["drag"]) * top * top
	var share := pow(maxf(vx, 0.0) / top, 3.0)
	return maxf(0.0, lerpf(float(row["engine_force"]) / mass, held_at_top, share))


## The engine's revs and load: idle at rest, climbing through each gear's share of the top speed and
## dropping at the change; the load is the throttle held. Off (not `running`): both 0.
func _update_engine(row: Dictionary, vx: float, throttle: float, dt: float) -> void:
	if not running:
		rpm = 0.0
		engine_load = 0.0
		return
	var gears := maxi(VehicleDriveConfig.gears, 1)
	var share := clampf(absf(vx) / float(row["top_speed"]), 0.0, 0.999) * gears
	var gear := int(share)
	var low := VehicleDriveConfig.idle_rpm if gear == 0 else 0.55
	var target := lerpf(low, 1.0, share - gear)
	target = maxf(
		target,
		VehicleDriveConfig.idle_rpm + 0.25 * absf(throttle) * (1.0 - share / gears),
	)
	rpm = move_toward(rpm, target, 3.0 * dt) if absf(rpm - target) < 0.3 else target
	engine_load = absf(throttle)


## The driver has sat down: the ignition cranks and the engine runs.
func start_engine() -> void:
	if running:
		return
	running = true
	vehicle.can_sleep = false  # Its wheels and revs follow the driver even at rest.
	vehicle.sleeping = false
	VehicleEvents.post(vehicle, &"ignition", vehicle.global_position)
	EventBus.post(&"engine", { "vehicle": vehicle, "kind": vehicle.kind, "stage": &"start" })


## Cut the engine (the driver has left the seat): nobody drives it, and it rolls to a stop.
func stop_engine() -> void:
	intent = { "throttle": 0.0, "steer": 0.0, "handbrake": false, "brake": false }
	if not running:
		return
	running = false
	vehicle.can_sleep = true
	EventBus.post(&"engine", { "vehicle": vehicle, "kind": vehicle.kind, "stage": &"stop" })


## The driver brakes to a stop (getting out at speed).
func brake_input(character: Node2D) -> void:
	if vehicle.driver() == character:
		intent = { "throttle": 0.0, "steer": 0.0, "handbrake": false, "brake": true }


## Post a `skid` start when the tyres begin to slide and a stop when they grip again.
func update_skid() -> void:
	var threshold := (
		VehicleDriveConfig.skid_stop_slip if _skidding else VehicleDriveConfig.skid_start_slip
	)
	var sliding: bool = slip > threshold and vehicle.speed() > VehicleDriveConfig.stop_speed
	if sliding == _skidding:
		return
	_skidding = sliding
	EventBus.post(&"skid", { "vehicle": vehicle, "stage": &"start" if sliding else &"stop" })
