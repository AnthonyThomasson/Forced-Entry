extends GameTest
## Ticket #344 rule 7 with #346's rest (`docs/vehicles.md` V11): a car at rest does no per-frame
## work, and the unseen line's answer to it still holds at once when it is shoved or boarded, and
## over a new 3D body from that body's first step: a car at the line is stopped, and one its
## civilian left across it, settled after it has slept, is let out.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a car's centre stops against the line's city face, and against its far face.
const STOP_Y := -250.0 + 16.0 + 110.0
const FAR_Y := -250.0 - 16.0 - 110.0
## Where a car's centre is once it is through: its tail beyond the line.
const THROUGH := -380.0
const AT := 75.0
## Where the car rests against the line: a hair into it, so a line it meets holds it from the first
## step of a shove.
const AGAINST := Vector2(AT, STOP_Y - 1.0)
## A car's top speed: it covers 21 px in a step, well into a line it does not yet meet.
const HARD := 1280.0
## How fast a car is shoved at a line from where it stands: 8 px a step.
const PUSH := 500.0
## Frames enough for a shoved car to roll back the whole way to a line it rolled clear of: it keeps
## rolling for more than a thousand px.
const ROLLING := 360
## Where the car is left just across the line, its nose 10 px into it: a line solid to it there
## would stop it. (A car deep in the line is not stopped even then, so it would show nothing.)
const ASTRIDE_Y := STOP_Y - 10.0


func describe() -> Dictionary:
	return {
		"name": "The unseen line holds a car that has been at rest",
		"description": "A car asleep at the line is stopped when shoved, also in the tick it is "
			+ "given a new 3D body; a civilian boards it and drives through; left across the line "
			+ "it rolls clear, over a new body too, and is stopped from then on.",
		"tags": ["checkpoint", "vehicle", "line"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(AT, 250), -PI * 0.5)
	s.actor(&"driver", &"puppet", Maps.at(-150, 800), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not await _arm_up(t, checkpoint.arm_out, car):
		return
	if not await _against_the_line(t, car):
		return
	await _shoved(t, car, "a car at rest, shoved")

	if not await _against_the_line(t, car):
		return
	if not await _shoved_on_a_new_body(t, car, Maps.dir(0, -HARD)):
		return
	await _held(t, car, "a car at rest given a new 3D body and shoved in that tick")

	if not await _boarded_and_driven(t, car):
		return
	if not await _left_across_and_shoved_clear(t, car):
		return
	await _left_across_on_a_new_body(t, car)


## Raise the arm over the car's lane for good, so the line alone is in the way.
func _arm_up(t: TestContext, arm: CheckpointPart, car: Node2D) -> bool:
	if not await _take_the_wheel(t, car):
		return false
	t.check(arm.request_open(car), "the arm opens")
	await t.seconds(1.2)
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out"):
		return false
	await VehicleRide.place(t, &"driver", Maps.at(-150, 800))
	return true


## The civilian boards the car at rest against the line and drives it through, then gets out past
## it.
func _boarded_and_driven(t: TestContext, car: Node2D) -> bool:
	if not await _against_the_line(t, car):
		return false
	if not await _take_the_wheel(t, car):
		return false
	t.puppet(&"driver").drive(1.0, 0.0, false)
	var through := await t.until(func(): return _own(car).y < THROUGH, 4.0)
	t.puppet(&"driver").drive(0.0, 0.0, false)
	t.check(through, "boarded by a civilian it drives through (%.0f)" % _own(car).y)
	car.linear_velocity = Vector2.ZERO
	await t.seconds(0.5)
	return t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out")


## A civilian gets out of the car astride the line; at rest it still passes until clear, and is
## stopped from then on: shoved back from where it rolled to.
func _left_across_and_shoved_clear(t: TestContext, car: Node2D) -> bool:
	if not await _left_across(t, car, -250.0):
		return false
	car.linear_velocity = Maps.dir(0, PUSH)
	if not await _rests(t, car):
		return false
	var y := _own(car).y
	if not t.require(y > STOP_Y, "shoved, the car left across the line rolls clear (%.0f)" % y):
		return false
	car.linear_velocity = Maps.dir(0, -PUSH)
	var nearest := y
	for i in ROLLING:
		await t.frames(1)
		nearest = minf(nearest, _own(car).y)
	t.check(
		nearest >= STOP_Y - 10.0 and nearest <= STOP_Y + 6.0,
		"once clear, shoved back, it meets the line and stops there (%.0f)" % nearest,
	)
	return true


## One left across the line and at rest, given a new 3D body, still passes: shoved on out in that
## tick it gets clear, and is stopped from then on.
func _left_across_on_a_new_body(t: TestContext, car: Node2D) -> void:
	if not await _left_across(t, car, ASTRIDE_Y):
		return
	if not await _shoved_on_a_new_body(t, car, Maps.dir(0, -PUSH)):
		return
	if not await _rests(t, car):
		return
	var y := _own(car).y
	if not t.require(y < FAR_Y, "left across it, over a new body, it rolls clear (%.0f)" % y):
		return
	car.linear_velocity = Maps.dir(0, PUSH)
	var nearest := y
	for i in ROLLING:
		await t.frames(1)
		nearest = maxf(nearest, _own(car).y)
	t.check(
		nearest <= FAR_Y + 10.0 and nearest >= FAR_Y - 6.0,
		"once clear, shoved back, it meets the line's far face (%.0f)" % nearest,
	)


## Leave the car at rest across the line at `y`, its civilian out and away.
func _left_across(t: TestContext, car: Node2D, y: float) -> bool:
	await VehicleRide.place(t, &"driver", Maps.at(-150, 800))
	await VehicleRide.move_vehicle(t, car, Maps.at(AT, 250), -PI * 0.5)
	if not await _take_the_wheel(t, car):
		return false
	await VehicleRide.move_vehicle(t, car, Maps.at(AT, y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	await t.seconds(0.5)
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out across it"):
		return false
	await VehicleRide.place(t, &"driver", Maps.at(-150, 800))
	return await _rests(t, car)


## The car, at rest, given a new 3D body (moved under another node) and set moving at `velocity` in
## the very tick that body is built, before its first step.
func _shoved_on_a_new_body(t: TestContext, car: Node2D, velocity: Vector2) -> bool:
	var shoved := [false]
	var shove := func(node: Node2D, _twin: Node3D) -> void:
		if node == car and not shoved[0]:
			shoved[0] = true
			car.linear_velocity = velocity
	var twins: TwinSpace = t.world.twin_space()
	twins.twinned.connect(shove)
	var holder := Node2D.new()
	t.world.add_child(holder)
	car.reparent(holder)
	var built := await t.until(func(): return shoved[0], 1.0)
	twins.twinned.disconnect(shove)
	return t.require(built, "premise: the car is given a new 3D body and shoved")


## The car, its driver's door free, with the civilian at its wheel.
func _take_the_wheel(t: TestContext, car: Node2D) -> bool:
	return t.require(
		await VehicleRide.board_by(t, &"driver", car, &"front_left")
			and car.driver() == t.actor(&"driver"),
		"the civilian takes the wheel",
	)


## Stand the car against the line, nose out of the district, and let it come to rest.
func _against_the_line(t: TestContext, car: Node2D) -> bool:
	await VehicleRide.move_vehicle(t, car, Maps.at(AGAINST.x, AGAINST.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	return await _rests(t, car)


## Wait until the car is asleep and does no per-frame work.
func _rests(t: TestContext, car: Node2D) -> bool:
	await t.frames(2)
	return t.require(
		await t.until(func(): return car.sleeping and not car.is_physics_processing(), 8.0),
		"premise: the car comes to rest",
	)


## The car, shoved out of the district as hard as it can drive, never gets into the line.
func _shoved(t: TestContext, car: Node2D, what: String) -> void:
	car.linear_velocity = Maps.dir(0, -HARD)
	await _held(t, car, what)


## The car, shoved out of the district from against the line, does not get into it.
func _held(t: TestContext, car: Node2D, what: String) -> void:
	var nearest := _own(car).y
	for i in 60:
		await t.frames(1)
		nearest = minf(nearest, _own(car).y)
	t.check(nearest >= STOP_Y - 6.0, "%s does not get into the line (%.0f)" % [what, nearest])


func _own(car: Node2D) -> Vector2:
	return Maps.frame().affine_inverse() * car.global_position
