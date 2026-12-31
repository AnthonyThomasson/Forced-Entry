extends GameTest
## V10 (#360): a vehicle is driven only through the wheels that touch the ground. Lifted clear, its
## driver's throttle, brake, steering and handbrake do nothing, nor does rolling, drag or the
## tyres' static hold: it keeps its velocity and spin. Stood over a pit, so that chosen wheels
## hang, each axle grips sideways by its own wheels down (one of two: half; none: none), and the
## engine and the brakes, handbrake and rolling resistance included, work by the share of all four
## that are down. No skid comes from an axle in the air. A car, far from the world's origin, set
## down afresh for each measure.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The car's spec (`docs/vehicles.md` V5): each axle's sideways grip, the engine's push from rest
## (engine force over mass), the brake, the handbrake's drag, rolling resistance and air drag.
const GRIP_FRONT := 850.0
const GRIP_REAR := 1100.0
const ENGINE := 372_000.0 / 400.0
const BRAKE := 850.0
const HANDBRAKE := 40.0
const ROLLING := 25.0
const DRAG := 0.00005
## The wheels hung over a pit, and the share of each axle's wheels left down.
const HUNG := {
	"all down": [1.0, 1.0],
	"front left up": [0.5, 1.0],
	"front up": [0.0, 1.0],
	"left side up": [0.5, 0.5],
	"rear up": [1.0, 0.0],
}
## Where each of those stands, the first on the open ground.
const AT := Vector2(6000, 6000)
const APART := Vector2(3000, 0)
## How far down a pit is (px), past a wheel's droop.
const PIT := 18.0
## A measure runs over this many physics steps, from this many after the car is set down.
const LEAD := 2
const SPAN := 6
## The pace of the sideways slide, of the roll and brakes and in the air (px/s).
const PACE := 400.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle drives only through the wheels on the ground",
		"description": "Airborne, a car's throttle, brake, steering and handbrake do nothing and "
			+ "it keeps its velocity and spin; with wheels over a pit its grip, engine and brakes "
			+ "fall by the wheels off, and an axle in the air never skids.",
		"tags": ["vehicle", "car", "3d", "drive", "suspension", "grip", "skid"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2000, 1200), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"car", &"car", Vector2(600, 600))
	s.actor(&"me", &"puppet", Vector2(1500, 1000))


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car", [&"me"]):
		return
	_dig(t)
	await t.frames(3)
	await _slides(t)
	await _skids(t)
	var car := t.vehicle(&"car") as Node2D
	await VehicleRide.move_vehicle(t, car, Vector2(600, 600), 0.0)
	if not t.require(
		await VehicleRide.board_by(t, &"me", car, &"front_left"),
		"the driver gets in",
	):
		return
	await _drives(t)
	await _airborne(t)
	await _skid_ends_aloft(t)


func _spot(how: String) -> Vector2:
	return AT + APART * HUNG.keys().find(how)


## The floor round each spot, a quarter of the plan per wheel of a car heading east (its left to
## the north): the pavement, or under a wheel `HUNG` names a floor far below it.
func _dig(t: TestContext) -> void:
	# left and right part 20 px off the middle: a car sliding right keeps its left wheels in theirs
	var quarters := [
		Rect2(0, -900, 900, 920), Rect2(0, 20, 900, 880),
		Rect2(-900, -900, 900, 920), Rect2(-900, 20, 900, 880),
	]
	# the wheels hung, by their place in the suspension's order
	var pits := {
		"all down": [], "front left up": [0], "front up": [0, 1], "left side up": [0, 2],
		"rear up": [2, 3],
	}
	for how: String in pits:
		for i in quarters.size():
			var quarter := Rect2(_spot(how) + (quarters[i] as Rect2).position, quarters[i].size)
			if i in pits[how]:
				Street.dig(t, quarter, PIT)
			else:
				Street.lay(t, quarter, "sidewalk", "Floor%d_%d" % [HUNG.keys().find(how), i])


## Set the car down at `at`, `height` px up, heading east and level, moving at `velocity` and
## turning at `spin`.
func _set_down(t: TestContext, at: Vector2, velocity: Vector2, spin: float, height := 0.0) -> void:
	var car := t.vehicle(&"car")
	var lead := TwinSpace.leader_of(car)
	lead.call(&"wake")
	lead.global_transform = Transform3D(Basis(), PlanSpace.lift(at, height))
	lead.force_update_transform()
	lead.set("linear_velocity", Vector3.ZERO)
	lead.set("angular_velocity", Vector3.ZERO)
	car.set("linear_velocity", velocity)
	car.set("angular_velocity", spin)


## The mean change a second of the car's velocity and spin over `SPAN` steps, and its velocity as
## the measure ends: `{ pushed, turned, ended }`.
func _measure(t: TestContext) -> Dictionary:
	var car := t.vehicle(&"car")
	await t.frames(LEAD)
	var from: Vector2 = car.get("linear_velocity")
	var spun: float = car.get("angular_velocity")
	await t.frames(SPAN)
	var over := SPAN / float(Engine.physics_ticks_per_second)
	var to: Vector2 = car.get("linear_velocity")
	return {
		"pushed": (to - from) / over,
		"turned": (float(car.get("angular_velocity")) - spun) / over,
		"ended": to,
	}


## The wheels its suspension says are down, front and rear, as shares of each axle.
func _down(t: TestContext) -> Array:
	var touching: Array = Street.suspension(t.vehicle(&"car")).get(&"touching")
	return [
		(int(touching[0]) + int(touching[1])) / 2.0, (int(touching[2]) + int(touching[3])) / 2.0,
	]


## Sliding straight to its right faster than its tyres can stop, it is slowed by each axle's grip
## times that axle's wheels down.
func _slides(t: TestContext) -> void:
	for how: String in HUNG:
		_set_down(t, _spot(how), Vector2(0, PACE), 0.0)
		var measured := await _measure(t)
		t.require(_down(t) == HUNG[how], "premise: %s: %s wheels down" % [how, _down(t)])
		var want: float = (GRIP_FRONT * HUNG[how][0] + GRIP_REAR * HUNG[how][1]) * 0.5
		t.expect_near(-(measured["pushed"] as Vector2).y, want, want * 0.05,
			"%s: the sideways slide is slowed by the grip down (px/s²)" % how)


## Turning about one axle, only the other slides: no skid when that one is in the air.
func _skids(t: TestContext) -> void:
	var car := t.vehicle(&"car")
	var spin := 3.0
	# turning about the rear axle (66 px back) the front slides, about the front (70) the rear
	var turns := [["front up", Vector2(0, 66.0 * spin)], ["rear up", Vector2(0, -70.0 * spin)]]
	for slide: Array in turns:
		for how: String in ["all down", slide[0]]:
			_set_down(t, _spot("all down"), Vector2.ZERO, 0.0)
			await t.frames(20)
			var mark := t.events_of(&"skid").size()
			_set_down(t, _spot(how), slide[1], spin)
			var most := 0.0
			for _frame in 6:
				await t.frames(1)
				most = maxf(most, float(car.call(&"slip")))
			var started := t.events_of(&"skid").slice(mark).any(
				func(d: Dictionary) -> bool: return d.get("stage") == &"start")
			var what := "the %s axle sliding, %s" % [slide[0].get_slice(" ", 0), how]
			if how == "all down":
				t.check(started and most > 0.08, "premise: %s: it skids (%.3f)" % [what, most])
			else:
				t.check(not started and most < 0.04,
					"%s: no skid from an axle in the air (%.3f)" % [what, most])


## The engine, the brake, the handbrake and rolling resistance work by the share of the four
## wheels down.
func _drives(t: TestContext) -> void:
	var rolling_drag := ROLLING + DRAG * PACE * PACE
	for how: String in ["all down", "rear up", "front left up"]:
		var share: float = (HUNG[how][0] + HUNG[how][1]) * 0.5
		# throttle from rest, the brake, the handbrake alone and nothing, from the pace
		for act: Array in [
			["the engine", 1.0, false, 0.0, (ENGINE - ROLLING) * share],
			["the brake", -1.0, false, PACE, (BRAKE + ROLLING) * share + DRAG * PACE * PACE],
			["the handbrake", 0.0, true, PACE, (HANDBRAKE + ROLLING) * share + DRAG * PACE * PACE],
			["rolling", 0.0, false, PACE, rolling_drag - ROLLING * (1.0 - share)],
		]:
			t.puppet(&"me").drive(act[1], 0.0, act[2])
			await t.frames(2)
			_set_down(t, _spot(how), Vector2(act[3], 0), 0.0)
			var measured := await _measure(t)
			var along: float = absf((measured["pushed"] as Vector2).x)
			t.expect_near(along, act[4], maxf(0.5, act[4] * 0.05),
				"%s, %s (px/s² along it)" % [how, act[0]])
	t.puppet(&"me").drive(0.0, 0.0, false)


## Lifted clear of the ground it keeps the velocity and spin it has, whatever the driver does; and a
## drift the tyres would hold still on the ground stays.
func _airborne(t: TestContext) -> void:
	var car := t.vehicle(&"car")
	var fly := Vector2(PACE, 150)
	for act: Array in [
		["full throttle", 1.0, 0.0, false, fly, 1.5],
		["braking", -1.0, 0.0, false, fly, 1.5],
		["steering with the handbrake", 0.0, 1.0, true, fly, 1.5],
		["coasting", 0.0, 0.0, false, fly, 1.5],
		["drifting slowly", 0.0, 0.0, false, Vector2(0.5, 0), 0.03],
	]:
		t.puppet(&"me").drive(act[1], act[2], act[3])
		await t.frames(2)
		_set_down(t, _spot("all down"), act[4], act[5], 200.0)
		var off := 0.0
		var spun := 0.0
		var most := 0.0
		for _frame in 30:
			await t.frames(1)
			off = maxf(off, (car.get("linear_velocity") as Vector2).distance_to(act[4]))
			spun = maxf(spun, absf(float(car.get("angular_velocity")) - float(act[5])))
			most = maxf(most, float(car.call(&"slip")))
		t.require(_down(t) == [0.0, 0.0] and Street.height(car) > 100.0,
			"premise: %s: it is in the air (%.0f px)" % [act[0], Street.height(car)])
		t.check(off < 0.5, "%s in the air keeps its velocity (%.2f px/s off)" % [act[0], off])
		t.check(spun < 0.01, "and its spin (%.3f rad/s off)" % spun)
		t.check(most == 0.0, "and does not slide (%.3f)" % most)
	t.puppet(&"me").drive(0.0, 0.0, false)


## A skid under way stops as the car leaves the ground.
func _skid_ends_aloft(t: TestContext) -> void:
	var car := t.vehicle(&"car")
	t.puppet(&"me").drive(0.0, 0.0, false)
	await t.frames(30)
	var mark := t.events_of(&"skid").size()
	_set_down(t, _spot("all down"), Vector2(0, PACE), 0.0)
	await t.frames(4)
	var stages := func() -> Array:
		return t.events_of(&"skid").slice(mark).map(func(d): return d.get("stage"))
	t.require(&"start" in stages.call(), "premise: a sideways slide skids")
	var at: Vector2 = car.global_position
	_set_down(t, at, car.get("linear_velocity"), 0.0, 100.0)
	await t.frames(3)
	t.check(&"stop" in stages.call(),
		"the skid stops as it leaves the ground (%s)" % [stages.call()])
