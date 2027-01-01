class_name VehicleSuspension
extends RefCounted
## Vehicles domain: the four wheels' suspension of one vehicle's 3D body (`docs/vehicles.md` V13),
## its `VehicleBody`'s `suspension`, stepped in the body's `_integrate_forces`. Each wheel feels the
## ground under it by a ray and pushes on the body at the wheel's point with a damped spring, which
## only pushes: a wheel holds its share of the weight with the body's origin level with the ground,
## more as it is pressed up and less as the body rises off it, and the damper acts against the
## body's motion at that wheel relative to the ground's, so a kerb rising under a wheel kicks it up.
## Gravity stays, but this step is what applies it (the body integrates its own forces, so that the
## weight and what holds it cancel to the last bit): only what the springs hold beyond or short of
## it is written to the velocities, so a vehicle settled on its springs is written nothing, lies
## exactly still and sleeps; a wheel with no ground within reach carries nothing and the body falls.
## The body rolls and pitches with what its four wheels push and with its own driving (`lean_by`),
## never past `tilt_cap`, and less toward where its hull would near level ground (`cap_toward`).
##
## **Ground** is `footing`'s (`VehicleGround`): the floors, a fallen door's leaf, and on them a dead
## body's thickness.

## About how far (px) the hull's end is from its middle: where a turn rate's speed is measured.
const END_ARM := 100.0

## The wheels, in the vehicle's frame (px): front left, front right, rear left, rear right.
var wheels: PackedVector2Array
## Whether each wheel reaches the ground, as of the last step (all of them before the first).
var touching: Array[bool] = [true, true, true, true]
## The height (px above the floor) of the ground under each wheel, as of the last step; `-INF` with
## none within reach.
var ground := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
## The share of the weight each wheel holds at rest: the two axles' levers from the centre of mass
## balanced, each axle's share split between its wheels.
var _shares := PackedFloat64Array()
## What the wheels stand on.
var footing := VehicleGround.new()
## The body it holds up: its tree is where the dead are found.
var _host: Node
## How far (px) a wheel's run up a bump is eased over (its radius), and how far (px) the furthest
## wheel is from the middle.
var _roll := 0.0
var _span := 0.0
## How high (px) above the ground the drive's forces find the centre of mass (the kind's
## `lean_height`).
var _lean_height := 0.0
## The floor each wheel felt the step before (NAN: none), and where the body was.
var _felt := PackedFloat64Array([NAN, NAN, NAN, NAN])
var _was := Vector3.INF
## The points the tilt cap keeps off the floor, in the body's frame (the hull's underside, held as
## low as `cap_clearance` between the axles), and how near a floor the physics engine already meets
## a shape (px).
var _under: PackedVector3Array
var _reach: float = ProjectSettings.get_setting(
		"physics/jolt_physics_3d/simulation/speculative_contact_distance") / RenderConfig.unit


## The suspension of `host`, a vehicle of kind row `row` whose drawn sill is `sill` px up.
func _init(row: Dictionary, sill: float, host: Node) -> void:
	_host = host
	_roll = (row["wheel_size"] as Vector2).x * 0.5
	_under = VehicleTwins.underside(row, sill, VehicleSuspensionConfig.cap_clearance)
	wheels = VehicleConfig.wheels_of(row)
	_lean_height = row["lean_height"]
	var front: float = row["axle_front"]
	var rear: float = row["axle_rear"]
	for i in wheels.size():
		_span = maxf(_span, wheels[i].length())
		var other := -rear if i < 2 else front  # `wheels_of` puts the front pair first
		_shares.append(other / (front - rear) * 0.5)


## One physics step: feel the ground under each wheel, give `state` what the springs and dampers
## push over its weight, and keep its lean within the cap.
func step(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	_forget_if_moved(state, dt)
	var xf := state.transform
	var centre := xf.origin + state.center_of_mass
	var space := state.get_space_state()
	_look_round(xf.origin, state.linear_velocity * dt)
	var held := 0.0
	var torque := Vector3.ZERO
	for i in wheels.size():
		var at := xf * PlanSpace.lift(wheels[i])
		var arm := at - centre
		var rising := (state.linear_velocity + state.angular_velocity.cross(arm)).y
		var push := _wheel(space, i, at, rising / RenderConfig.unit, dt)
		held += push
		torque += arm.cross(Vector3.UP * push * RenderConfig.unit)
	_give(state, held, torque / state.inverse_mass, dt)
	hold_upright(state, dt)


## Lean `state`'s body by `driven`, what the drive's forces at the ground did to its velocity this
## step (plan px/s²): acting that far below the centre of mass, they pitch and roll it on the
## springs (tail down under the engine, nose down braking, outward in a turn), within the cap.
func lean_by(state: PhysicsDirectBodyState3D, driven: Vector2) -> void:
	var arm := Vector3.DOWN * _lean_height * RenderConfig.unit
	var turn := (state.inverse_inertia_tensor * arm.cross(PlanSpace.lift(driven))
			/ state.inverse_mass * state.step)
	turn.y = 0.0
	if turn.length() * END_ARM <= VehicleSuspensionConfig.still:
		return
	state.angular_velocity += turn
	hold_upright(state, state.step)


## The share of the front (x) and rear (y) axle's wheels that touch the ground, as of the last step.
func down() -> Vector2:
	return Vector2(int(touching[0]) + int(touching[1]), int(touching[2]) + int(touching[3])) * 0.5


## The one height (px) of the ground under all four wheels of a body standing as `xf` says: `NAN`
## when it differs between them, `-INF` with none under any. It is kept as each wheel's `ground`,
## and `touching` as the body will stand: set down on a level ground, else where `xf` has it.
func level_under(space: PhysicsDirectSpaceState3D, xf: Transform3D) -> float:
	var level := 0.0
	var heights := PackedFloat64Array()
	_look_round(xf.origin, Vector3.ZERO)
	for i in wheels.size():
		var at := xf * PlanSpace.lift(wheels[i])
		var plan := PlanSpace.plan_of(at)
		var felt := footing.floor_under(space, plan, at.y / RenderConfig.unit)
		felt += footing.rise_on_floor(plan, _roll)
		ground[i] = felt
		heights.append(at.y / RenderConfig.unit)
		level = felt if i == 0 or is_equal_approx(felt, level) else NAN
	for i in wheels.size():
		var height := level if is_finite(level) else heights[i]
		touching[i] = height - ground[i] <= VehicleSuspensionConfig.droop
	return level


## Find what lies about for a body at the 3D point `at` that moves `moved` in a step.
func _look_round(at: Vector3, moved: Vector3) -> void:
	var reach := _span + _roll + PlanSpace.plan_of(moved).length()
	footing.look_round(_host.get_tree(), PlanSpace.plan_of(at), reach)


## The furthest (rad) the body may lean toward `way` (a unit plan direction in its own frame, x its
## nose): `tilt_cap`, or less where a point of `_under` would by then be as near level ground as
## the physics engine already meets it (`speculative_contact_distance`).
func cap_toward(way: Vector2) -> float:
	var cap := VehicleSuspensionConfig.tilt_cap
	for point in _under:
		var out := point.x * way.x + point.z * way.y
		if out > 0.0:
			cap = minf(cap, asin(clampf((point.y / RenderConfig.unit - _reach)
					/ (out / RenderConfig.unit), 0.0, 1.0)))
	return cap


## The cap on a lean that turns a body standing as `basis` about the flat unit `axis`.
func _cap_about(basis: Basis, axis: Vector3) -> float:
	# the way its top tips, in its own frame
	var tipped := basis.inverse() * axis.cross(Vector3.UP)
	return cap_toward(Vector2(tipped.x, tipped.z).normalized())


## Keep the body's lean within its cap: its roll and pitch rates are cut to what a step of `dt` s
## would take it to the cap by, and a lean already past it is turned back to it about the centre of
## mass.
func hold_upright(state: PhysicsDirectBodyState3D, dt: float) -> void:
	var xf := state.transform
	var up := xf.basis.y.normalized()
	var lean := up.angle_to(Vector3.UP)
	var spin := state.angular_velocity
	var axis := Vector3.UP.cross(up) if lean > 1e-4 else Vector3(spin.x, 0.0, spin.z)
	if axis.length_squared() < 1e-12:
		return
	axis = axis.normalized()
	var cap := _cap_about(xf.basis, axis)
	var outward := spin.dot(axis)
	if lean + outward * dt > cap:
		state.angular_velocity = spin - axis * (outward - maxf(0.0, cap - lean) / dt)
	if lean <= cap:
		return
	var turned := Basis(axis, cap - lean) * xf.basis
	var centre := xf.origin + state.center_of_mass
	state.transform = Transform3D(turned, centre - turned * state.center_of_mass_local)


## Forget the ground felt under the wheels when the body is not where its own velocity took it
## (`state`, a step of `dt` s on): a script has put it there.
func _forget_if_moved(state: PhysicsDirectBodyState3D, dt: float) -> void:
	var drift := state.transform.origin - _was - state.linear_velocity * dt
	if drift.length() > VehicleSuspensionConfig.jump * RenderConfig.unit:
		_felt.fill(NAN)
	_was = state.transform.origin


## Feel the ground under wheel `i`, standing at the 3D point `at` and rising at `rising` px/s, and
## return what it pushes, as its share of an acceleration (px/s²): 0 off the ground or pulling.
func _wheel(space: PhysicsDirectSpaceState3D, i: int, at: Vector3, rising: float,
		dt: float) -> float:
	var height := at.y / RenderConfig.unit
	var plan := PlanSpace.plan_of(at)
	var floor_at := footing.floor_under(space, plan, height)
	ground[i] = floor_at + footing.rise_on_floor(plan, _roll)
	touching[i] = height - ground[i] <= VehicleSuspensionConfig.droop
	if not touching[i]:
		_felt[i] = NAN
		return 0.0
	# how fast the floor rises under the wheel. What lies on it (a body, a fallen leaf) only
	# presses the spring: a damper kicked by their 6 px would launch the vehicle, and one that
	# turns up under a standing wheel would kick it
	var climbing := 0.0 if is_nan(_felt[i]) else (floor_at - _felt[i]) / dt
	_felt[i] = floor_at
	var omega := TAU * VehicleSuspensionConfig.frequency
	var push := (VehicleCollisionConfig.gravity
			+ omega * omega * (ground[i] - height)
			+ 2.0 * VehicleSuspensionConfig.damping * omega * (climbing - rising))
	return maxf(0.0, push) * _shares[i]


## Write what the springs hold (`held`, px/s²) over `state`'s gravity, and turn it by `torque` (3D,
## mass included), to its velocities, each only when it matters. With the springs balanced, a creep
## left over is taken away: a settled body lies exactly still. A speed that is nothing but the
## solver's rounding (a contact leaves 1e-20) is left: taking it away each step would be a write
## each step, and the body would never sleep.
func _give(state: PhysicsDirectBodyState3D, held: float, torque: Vector3, dt: float) -> void:
	var still := VehicleSuspensionConfig.still
	var change := (held + state.total_gravity.y / RenderConfig.unit) * dt
	var velocity := state.linear_velocity
	if absf(change) > still:
		velocity.y += change * RenderConfig.unit
	elif (not is_zero_approx(velocity.y)
			and absf(velocity.y) < VehicleSuspensionConfig.creep * RenderConfig.unit):
		velocity.y = 0.0
	if velocity.y != state.linear_velocity.y:
		state.linear_velocity = velocity
	var turn := state.inverse_inertia_tensor * torque * dt
	turn.y = 0.0
	turn = _short_of_cap(state.transform.basis, turn)
	var spin := state.angular_velocity
	if turn.length() * END_ARM > still:
		spin += turn
	else:
		var rocking := Vector2(spin.x, spin.z)
		if (not rocking.is_zero_approx()
				and rocking.length() * END_ARM < VehicleSuspensionConfig.creep):
			spin = Vector3(0.0, spin.y, 0.0)
	if spin != state.angular_velocity:
		state.angular_velocity = spin


## `turn` (a flat turn rate, rad/s) of a body standing as `basis`, without what would lean it
## further once it leans as far as its cap lets it: asked for step after step and cut again each
## time, it would never let the body sleep.
func _short_of_cap(basis: Basis, turn: Vector3) -> Vector3:
	var up := basis.y.normalized()
	var lean := up.angle_to(Vector3.UP)
	if lean <= VehicleSuspensionConfig.cap_slack:
		return turn
	var axis := Vector3.UP.cross(up).normalized()
	if lean < _cap_about(basis, axis) - VehicleSuspensionConfig.cap_slack:
		return turn
	return turn - axis * maxf(0.0, turn.dot(axis))
