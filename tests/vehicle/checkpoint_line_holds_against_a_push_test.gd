extends GameTest
## Ticket #344 rule 7: no car puts a fighter past the unseen line. A fighter sits at the wheel
## of a car nosed against the line with the arms up, and a civilian, whom the line lets pass, drives
## a car and then a van into its back and holds the throttle: the fighter's car stays city side.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## The line's city face, own y, and how far a car bearing on it may be squeezed into it (px).
const FACE := -250.0 + 16.0
const SQUEEZE := 8.0
## Where the fighter's car's centre stands with its nose on the face.
const NOSED := Vector2(75, FACE + 110.0)
const PARK := Vector2(-90, 800)
const HOMES := { &"invader": Vector2(-190, 950), &"driver": Vector2(-90, 950) }
## The run-ups (px) a pusher starts behind the fighter's car.
const RUN_UPS := [4.0, 300.0]


func describe() -> Dictionary:
	return {
		"name": "A civilian's car or van cannot push a fighter's car past the unseen line",
		"description": "An invader sits in a car nosed against the line, arms up; a civilian "
			+ "drives a car and a van into its back and keeps pushing. It never crosses.",
		"tags": ["checkpoint", "vehicle", "line"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.vehicle(&"mine", &"car", Maps.at(PARK.x, PARK.y), -PI * 0.5)
	s.vehicle(&"car", &"car", Maps.at(75, 300), -PI * 0.5)
	s.vehicle(&"van", &"van", Maps.at(-120, 300), -PI * 0.5)
	var strong := { "health:maximum": 1.0e6 }
	s.actor(&"invader", &"puppet", _home(&"invader"),
			strong.merged({ "faction": Factions.INVADER }))
	s.actor(&"driver", &"puppet", _home(&"driver"),
			strong.merged({ "faction": Factions.CIVILIAN }))


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var mine := t.vehicle(&"mine") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"invader", mine, &"front_left")
				and mine.driver() == t.actor(&"invader"),
			"the invader takes the wheel of its car",
	):
		return
	for id: StringName in [&"car", &"van"]:
		var pusher := t.vehicle(id) as Node2D
		await _to(t, mine, PARK)
		await _to(t, pusher, Vector2(75, 300))
		if not t.require(
				await VehicleRide.board_by(t, &"driver", pusher, &"front_left")
					and pusher.driver() == t.actor(&"driver"),
				"the civilian takes the wheel of the %s" % id,
		):
			return
		for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
			t.check(arm.request_open(pusher), "%s opens for the %s" % [arm.name, id])
		await t.seconds(1.2)
		for run_up: float in RUN_UPS:
			for throttle: float in [0.0, 1.0]:
				var how := "a %s from %.0f px, the fighter %s" % [
					id, run_up, "driving on" if throttle > 0.0 else "idle",
				]
				var push := { "run_up": run_up, "throttle": throttle, "how": how }
				await _push(t, mine, pusher, push)
		await _to(t, pusher, Vector2(-120, 600))
		t.check(await VehicleRide.exit(t, &"driver"), "the civilian gets out of the %s" % id)
		await VehicleRide.place(t, &"driver", _home(&"driver"))


## `pusher` drives into the back of the nosed car for 3 s from `push.run_up` px behind, while the
## nosed car's driver holds `push.throttle`; no corner of the nosed car gets past the line.
func _push(t: TestContext, mine: Node2D, pusher: Node2D, push: Dictionary) -> void:
	var run_up: float = push["run_up"]
	var throttle: float = push["throttle"]
	var how: String = push["how"]
	await _to(t, mine, NOSED)
	var length: float = (VehicleConfig.kinds[pusher.kind]["size"] as Vector2).x
	await _to(t, pusher, Vector2(75, NOSED.y + 110.0 + run_up + length * 0.5))
	var nose := _deepest(mine)
	var from := _deepest(pusher)
	var reached := INF
	var deadline := t.time + 3.0
	while t.time < deadline:
		t.puppet(&"driver").drive(1.0, 0.0, false)
		t.puppet(&"invader").drive(throttle, 0.0, false)
		await t.frames(1)
		nose = minf(nose, _deepest(mine))
		reached = minf(reached, _deepest(pusher))
	t.puppet(&"driver").drive(0.0, 0.0, false)
	t.puppet(&"invader").drive(0.0, 0.0, false)
	t.check(reached < from and reached <= NOSED.y + 110.0 + 6.0,
			"%s: premise, it reaches the car (nose at %.0f)" % [how, reached])
	t.check(mine.driver() == t.actor(&"invader"), "%s: premise, the fighter drives still" % how)
	t.check(nose >= FACE - SQUEEZE, "%s: the car stays this side (nose at %.1f)" % [how, nose])


## The own y of the corner of `car` furthest out of the district.
func _deepest(car: Node2D) -> float:
	var back := Maps.frame().affine_inverse()
	var out := INF
	for p: Vector2 in car.global_transform * VehicleConfig.outline_of(car.row):
		out = minf(out, (back * p).y)
	return out


## Stand `car` at own point `at`, nose out of the district, at rest.
func _to(t: TestContext, car: Node2D, at: Vector2) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	await t.frames(1)


func _home(id: StringName) -> Vector2:
	return Maps.at(HOMES[id].x, HOMES[id].y)
