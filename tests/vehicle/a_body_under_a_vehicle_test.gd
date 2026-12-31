extends GameTest
## V10 (#360), beside `vehicle/bumps_over_a_body`: what is and is not ground for a wheel, and what a
## body does to a vehicle that stands. A plate is passed over with no bump; a living character is
## struck and never driven up on; a car rolling to rest on a dead body sleeps on it; a person dying
## beside or under a parked car does not wake it; a body turning up under the wheel of a standing
## car presses it up without a kick; and a car that runs someone down rides over them gently.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
## Where the plate's lane runs, on the arena's own floor, and that floor's height.
const PLATE_AT := Vector2(900, 300)
const ARENA_FLOOR := 0.1
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 0)
## The front right wheel of a car, from its middle.
const FRONT_RIGHT := Vector2(70, 50)
## The most a standing car's rise or fall may change in one step (px/s) as a body turns up under
## one wheel: a spring's push is about 4, a damper kicked by the body's height over 20.
const KICK := 8.0
## A body's trunk is 6 px thick or more: a wheel on it is raised this much.
const FELT := 5.8


func describe() -> Dictionary:
	return {
		"name": "A body under a vehicle",
		"description": "Plates give no bump, a living character is struck not climbed, a car at "
			+ "rest on a body sleeps, a death by a parked car does not wake it, a body turning up "
			+ "under a standing car does not kick it and a car rides gently over whom it kills.",
		"tags": ["vehicle", "car", "3d", "suspension", "body", "death", "sleep", "collision"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1800, 1400), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.object(&"plate", "plate", PLATE_AT + Vector2(0, FRONT_RIGHT.y))
	for i in 7:
		var id: StringName = [&"plates", &"living", &"rests", &"beside", &"under", &"idles",
				&"kills"][i]
		s.vehicle(id, &"car", Vector2(250 + 450 * (i % 4), 700 + 300 * int(i / 4.0)))
	for i in 6:
		var id: StringName = [&"alive", &"lies", &"dies", &"slid", &"turns_up", &"run_down"][i]
		s.actor(id, &"puppet", Vector2(100 + 120 * i, 1300))
	s.actor(&"driver", &"puppet", Vector2(1600, 1300))


func run(t: TestContext) -> void:
	for i in 6:
		# the last lane is the car that kills: it runs on
		var long := 6000.0 if i == 5 else 2800.0
		Street.lay(t, Rect2(_cell(i) - Vector2(900, 300), Vector2(long, 600)), "asphalt", "R%d" % i)
	await t.frames(3)
	if not Probe.ready(t, &"plates", [&"driver"]):
		return
	await _idles(t)
	await _drives(t)


func _cell(i: int) -> Vector2:
	return AT + CELL * i


func _car(t: TestContext, id: StringName) -> Node2D:
	return t.vehicle(id) as Node2D


## The standing cars: parked ones a person dies beside and under, and an idling one a body turns up
## under.
func _idles(t: TestContext) -> void:
	var beside := _car(t, &"beside")
	var under := _car(t, &"under")
	var idles := _car(t, &"idles")
	beside.global_position = _cell(1)
	under.global_position = _cell(2)
	idles.global_position = _cell(3)
	await VehicleRide.place(t, &"driver", VehicleFrame.stand_point(idles, &"front_left"))
	t.puppet(&"driver").use()
	var seated := func() -> bool: return t.actor(&"driver").use.is_in_vehicle()
	if not t.require(await t.until(seated, 8.0), "premise: the driver sits, the engine running"):
		return
	await t.seconds(1.5)
	if not t.require(Street.asleep(beside) and Street.asleep(under), "premise: both are asleep"):
		return
	if not t.require(not Street.asleep(idles), "premise: the idling car is awake"):
		return
	await _deaths_by_parked_cars(t, beside, under)
	await _turns_up(t, idles)


## One dies standing against the parked car's front wheel; another, already dead, is slid under the
## wheel of the other parked car. Neither car wakes.
func _deaths_by_parked_cars(t: TestContext, beside: Node2D, under: Node2D) -> void:
	var dies: Node2D = t.actor(&"dies")
	var slid: Node2D = t.actor(&"slid")
	dies.global_position = beside.global_position + Vector2(FRONT_RIGHT.x, 75)
	if not await Bumps.lay_dead(t, [slid], [_cell(2) + Vector2(0, 250)]):
		return
	slid.global_position += under.global_position + FRONT_RIGHT - slid.health.blood_origin()
	dies.health.take_damage(10_000.0)
	var woke := 0
	for _i in 360:
		await t.frames(1)
		woke += int(not Street.asleep(beside)) + int(not Street.asleep(under))
	t.check(dies.anatomy.ragdoll.is_settled(), "premise: who died beside the car lies still")
	t.check(woke == 0, "a death beside or under a parked car never wakes it (%d frames)" % woke)


## A body turns up under the front right wheel of the standing, awake car.
func _turns_up(t: TestContext, idles: Node2D) -> void:
	var dead: Node2D = t.actor(&"turns_up")
	if not await Bumps.lay_dead(t, [dead], [_cell(3) + Vector2(0, 250)]):
		return
	var lead := TwinSpace.leader_of(idles) as RigidBody3D
	var level := Street.height(idles)
	var was := 0.0
	var kick := 0.0
	var high := -INF
	var felt := 0.0
	dead.global_position += idles.global_position + FRONT_RIGHT - dead.health.blood_origin()
	for _i in 120:
		await t.frames(1)
		var rising := lead.linear_velocity.y / RenderConfig.unit
		kick = maxf(kick, absf(rising - was))
		was = rising
		high = maxf(high, Street.height(idles))
		felt = maxf(felt, float(Bumps.felt(idles)[1]) - Street.ROAD)
	t.check(felt >= FELT, "premise: the wheel stands on the body (%.2f px)" % felt)
	t.check(high - level > 0.3 and high - level <= Bumps.CAP,
			"the car is pressed up by it (%.2f px)" % (high - level))
	t.check(kick <= KICK, "it is not kicked (%.2f px/s in a step)" % kick)


## The rolling cars: over a plate, into a living character, to rest on a body, and over one it
## kills.
func _drives(t: TestContext) -> void:
	var plates := _car(t, &"plates")
	var living := _car(t, &"living")
	var rests := _car(t, &"rests")
	var kills := _car(t, &"kills")
	var lies: Node2D = t.actor(&"lies")
	if not await Bumps.lay_dead(t, [lies], [_cell(0) + Vector2(170, FRONT_RIGHT.y)]):
		return
	var lay := Bumps.lie(lies)
	plates.global_position = PLATE_AT - Vector2(250, 0)
	living.global_position = _cell(4)
	rests.global_position = _cell(0)
	kills.global_position = _cell(5)
	var alive: Node2D = t.actor(&"alive")
	alive.global_position = _cell(4) + Vector2(220, FRONT_RIGHT.y)
	var run_down: Node2D = t.actor(&"run_down")
	run_down.global_position = _cell(5) + Vector2(220, 0)
	await t.seconds(1.0)
	var flat := TwinSpace.twin_for(t.object(&"plate"))
	if not t.require(
		flat is ItemBody and flat.collision_layer == PhysicsLayers.TWIN_WALKOVER,
		"premise: the plate lies flat"
	):
		return
	plates.set("linear_velocity", Vector2(300, 0))
	living.set("linear_velocity", Vector2(200, 0))
	# rolling resistance stops it with its front wheel on the body, 100 px on
	rests.set("linear_velocity", Vector2(sqrt(2.0 * Street.ROLLING * 100.0), 0))
	kills.set("linear_velocity", Vector2(500, 0))
	var seen := { "plate": 0.0, "alive": 0.0, "down": 0.0, "lift": 0.0, "tilt": 0.0, "snap": 0.0,
		"clear": true, "was": Vector2.ZERO, "change": Vector2.ZERO }
	for frame in 420:
		await t.frames(1)
		_sample(t, seen, frame)
	t.check(plates.global_position.x > PLATE_AT.x + 100.0, "premise: the car passes the plate")
	t.check(seen["plate"] < 0.01, "a plate gives no bump (%.2f px)" % seen["plate"])
	t.check(not alive.health.is_dead and alive.health.current < alive.health.maximum,
			"the living character is struck (%.1f hp)" % alive.health.current)
	t.check(seen["alive"] < 0.01, "and is never driven up on (%.2f px)" % seen["alive"])
	_check_rest(t, rests, lies, lay)
	t.check(run_down.health.is_dead and kills.global_position.x > run_down.global_position.x,
			"premise: the car kills and passes on")
	t.check(seen["down"] >= FELT, "its wheels ride over whom it killed (%.2f px)" % seen["down"])
	t.check(seen["lift"] <= 9.0 and seen["tilt"] <= 3.5 and seen["snap"] <= 0.5,
			"gently (%.2f px up, %.2f deg, %.3f snap)" % [seen["lift"], seen["tilt"], seen["snap"]])
	t.check(seen["clear"], "its hull meeting no floor")


func _sample(t: TestContext, seen: Dictionary, frame: int) -> void:
	for felt: float in Bumps.felt(_car(t, &"plates")):
		seen["plate"] = maxf(seen["plate"], felt - ARENA_FLOOR)
	if not t.actor(&"alive").health.is_dead:
		for felt: float in Bumps.felt(_car(t, &"living")):
			seen["alive"] = maxf(seen["alive"], felt - Street.ROAD)
	var kills := _car(t, &"kills")
	for felt: float in Bumps.felt(kills):
		seen["down"] = maxf(seen["down"], felt - Street.ROAD)
	seen["lift"] = maxf(seen["lift"], Street.height(kills) - Street.ROAD)
	seen["tilt"] = maxf(seen["tilt"], rad_to_deg(Street.tilt(kills)))
	seen["clear"] = seen["clear"] and Street.clear_of_floors(t, kills)
	var lean := Vector2(Street.pitch(kills), Street.roll(kills)) * 180.0 / PI
	var change: Vector2 = lean - (seen["was"] as Vector2)
	if frame > 2:
		seen["snap"] = maxf(seen["snap"], (change - (seen["change"] as Vector2)).length())
	seen["was"] = lean
	seen["change"] = change


func _check_rest(t: TestContext, car: Node2D, dead: Node2D, lay: Array) -> void:
	var felt := float(Bumps.felt(car)[1]) - Street.ROAD
	t.check(car.speed() == 0.0 and felt >= FELT, "a car rolls to rest on a body (%.2f px)" % felt)
	t.check(Street.height(car) - Street.ROAD > 0.3, "held up by it (%.2f px)" %
			(Street.height(car) - Street.ROAD))
	t.check(Street.asleep(car), "and sleeps there")
	t.check(Bumps.lie(dead) == lay and dead.anatomy.ragdoll.is_settled(), "the body unmoved")
