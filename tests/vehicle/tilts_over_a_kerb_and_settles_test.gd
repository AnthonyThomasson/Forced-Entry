extends GameTest
## V10 (#360): a car or van leans as it goes over the 3 px kerb and then settles, rather than
## staying locked upright through the climb: the nose up going up, down going down, and rolling too
## when it meets the kerb at 45 degrees. Each wheel is read on its own floor while the vehicle
## straddles the kerb.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 3400)
const KERB_AT := 600.0
const SHORT := 20.0
const PACE := 250.0
## A kerb leans a car or van about 1.5 degrees: at least this (rad), and no more than the cap.
const LEANED := deg_to_rad(0.7)
const CAP := deg_to_rad(3.5)
## Level again: this near upright (rad).
const LEVEL := deg_to_rad(0.2)
const FRAMES := 180
## Each lane: kind, the floor before the kerb and after it, the heading.
const LANES := [
	[&"car", Street.ROAD, Street.PAVEMENT, 0.0],
	[&"car", Street.PAVEMENT, Street.ROAD, 0.0],
	[&"car", Street.ROAD, Street.PAVEMENT, PI / 4.0],
	[&"van", Street.ROAD, Street.PAVEMENT, 0.0],
	[&"van", Street.PAVEMENT, Street.ROAD, 0.0],
	[&"van", Street.ROAD, Street.PAVEMENT, PI / 4.0],
]


func describe() -> Dictionary:
	return {
		"name": "A vehicle tilts over a kerb and settles",
		"description": "Cars and vans coasting up and down a kerb, straight and at 45 degrees, "
			+ "pitch (and roll) as they cross it, then stand level again.",
		"tags": ["vehicle", "car", "van", "3d", "kerb", "suspension", "tilt"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 2600), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for i in LANES.size():
		s.vehicle(_id(i), LANES[i][0], Vector2(200 + 450 * i, 1000))


func run(t: TestContext) -> void:
	for i in LANES.size():
		if not Probe.ready(t, _id(i)):
			return
	_lay_street(t)
	await t.frames(3)
	for i in LANES.size():
		var car := t.vehicle(_id(i)) as Node2D
		var heading: float = LANES[i][3]
		car.global_position = _origin(i) + Vector2(
			KERB_AT - SHORT - Street.nose(LANES[i][0], heading), 0)
		car.global_rotation = heading
	await t.seconds(1.0)
	var runs: Array[Dictionary] = []
	for i in LANES.size():
		var car := t.vehicle(_id(i))
		runs.append({ "nose": 0.0, "side": 0.0, "straddled": false, "over": -1 })
		car.set("linear_velocity", Vector2.RIGHT.rotated(LANES[i][3]) * PACE)
	for frame in FRAMES:
		await t.frames(1)
		for i in LANES.size():
			_sample(t, i, runs[i], frame)
	for i in LANES.size():
		_judge(t, i, runs[i])


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % 3, int(i / 3.0))


func _lay_street(t: TestContext) -> void:
	for i in LANES.size():
		var turned: bool = LANES[i][3] != 0.0
		var corner := _origin(i) + Vector2(0, -250)
		var height := 3000.0 if turned else 500.0
		for k in 2:
			var from: float = [0.0, KERB_AT][k]
			var to: float = [KERB_AT, 3000.0][k]
			var key := "sidewalk" if LANES[i][1 + k] == Street.PAVEMENT else "asphalt"
			var rect := Rect2(corner + Vector2(from, 0), Vector2(to - from, height))
			Street.lay(t, rect, key, "Slab%d_%d" % [i, k])


## Keep the furthest the nose and the right side leant, and whether the wheels read two floors.
func _sample(t: TestContext, i: int, run_of: Dictionary, frame: int) -> void:
	var car := t.vehicle(_id(i)) as Node2D
	var pitch := Street.pitch(car)
	var roll := Street.roll(car)
	if absf(pitch) > absf(run_of["nose"]):
		run_of["nose"] = pitch
	if absf(roll) > absf(run_of["side"]):
		run_of["side"] = roll
	var suspension: Object = TwinSpace.leader_of(car).get(&"suspension")
	if suspension != null:
		var felt: PackedFloat64Array = suspension.get(&"ground")
		var low := minf(felt[0], minf(felt[1], minf(felt[2], felt[3])))
		var high := maxf(felt[0], maxf(felt[1], maxf(felt[2], felt[3])))
		if is_equal_approx(low, Street.ROAD) and is_equal_approx(high, Street.PAVEMENT):
			run_of["straddled"] = true
	var back := Street.reach(LANES[i][0], LANES[i][3], false)
	if run_of["over"] < 0 and car.global_position.x - _origin(i).x + back > KERB_AT:
		run_of["over"] = frame


func _judge(t: TestContext, i: int, run_of: Dictionary) -> void:
	var up: bool = LANES[i][2] == Street.PAVEMENT
	var turned: bool = LANES[i][3] != 0.0
	var what := "the %s going %s%s" % [
		LANES[i][0], "up" if up else "down", " at 45 degrees" if turned else "",
	]
	if not t.require(run_of["over"] >= 0, "%s gets over the kerb" % what):
		return
	var nose: float = run_of["nose"] * (1.0 if up else -1.0)
	t.check(
		nose >= LEANED and nose <= CAP,
		"%s pitches its nose %s (%.2f deg)"
			% [what, "up" if up else "down", rad_to_deg(run_of["nose"])],
	)
	if turned:
		t.check(
			absf(run_of["side"]) >= LEANED * 0.5 and absf(run_of["side"]) <= CAP,
			"%s rolls as well (%.2f deg)" % [what, rad_to_deg(run_of["side"])],
		)
	t.check(run_of["straddled"], "%s reads wheels on both floors as it crosses" % what)
	var car := t.vehicle(_id(i))
	var rest := Street.PAVEMENT if up else Street.ROAD
	t.check(
		Street.tilt(car) <= LEVEL and absf(Street.height(car) - rest) < 0.25,
		"%s is level again on its new floor (%.3f deg, %.2f px)"
			% [what, rad_to_deg(Street.tilt(car)), Street.height(car)],
	)
