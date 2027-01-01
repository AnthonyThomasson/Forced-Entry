extends GameTest
## V13 (#360): a car and a van cross the seams between the street's floor slabs, and the 3 px kerb
## up and down, both straight and at 45 degrees, from 100 px/s to top speed (a car 1280, a van 880),
## far from the world's origin (near it the twin space's ground plane holds a vehicle level with the
## pavement and hides the fault): none is stopped or launched, none loses much more speed than on a
## flat road, and each is steady again within a second. Coasting lanes are set rolling with their
## nose just short of the kerb, so fast that their leading wheel meets it at the lane's pace; a few
## more are driven at 100 px/s by a driver, the engine pushing, as a car is in play. Each lane has
## a flat lane of one slab beside it, of the same kind, pace and heading, to be measured against.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The spec's numbers: the pace each kind is tried at, its top speed last.
const SPEEDS := { &"car": [100.0, 500.0, 900.0, 1280.0], &"van": [100.0, 500.0, 880.0] }
## The pace of the driven lanes (px/s), their kinds' cases.
const DRIVEN := 100.0
## What each lane crosses: the floor before the kerb, after it and the heading. A `flat` lane is one
## slab of road; `seams` and `seams45` are the road cut into slabs.
const CASES := {
	"flat": [Street.ROAD, Street.ROAD, 0.0],
	"seams": [Street.ROAD, Street.ROAD, 0.0],
	"seams45": [Street.ROAD, Street.ROAD, PI / 4.0],
	"up": [Street.ROAD, Street.PAVEMENT, 0.0],
	"down": [Street.PAVEMENT, Street.ROAD, 0.0],
	"up45": [Street.ROAD, Street.PAVEMENT, PI / 4.0],
	"down45": [Street.PAVEMENT, Street.ROAD, PI / 4.0],
}
## The most a vehicle may rise over the higher floor (px), and lose of its speed beyond what the
## flat road costs.
const RISE := 9.0
const LOSS := 0.05
## Steady means this near the level it rests at (px) and this near upright (rad), from this long
## (frames) after the last wheel is over until this long after.
const STEADY_HEIGHT := 0.25
const STEADY_TILT := 0.006
const SETTLE := 60
const WATCH := 90
## A lane's kerb is this far (px) along it, the nose started this far short of it.
const KERB_AT := 600.0
const SHORT := 5.0
const SLAB := 150.0
## Where the lanes stand, far from the origin, each in a cell of its own.
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 3400)
const COLUMNS := 8
## The most the drive may take (s).
const DRIVE_TIME := 12.0


func describe() -> Dictionary:
	return {
		"name": "Vehicles cross street slab seams and kerbs at any speed",
		"description": "Cars and vans coasting from 100 px/s to top speed, and driven at 100, over "
			+ "road seams and a 3 px kerb up and down, straight and at 45 degrees: none is "
			+ "stopped or launched, none loses much speed, each is steady within a second.",
		"tags": ["vehicle", "car", "van", "3d", "floor", "kerb", "street", "suspension"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 4000), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var lanes := _lanes()
	var driver := 0
	for i in lanes.size():
		# parked near the origin until the street is laid
		s.vehicle(_id(i), lanes[i]["kind"], _parking(i))
		if lanes[i]["driven"]:
			s.actor(_driver(i), &"puppet", Vector2(2800, 200 + 150 * driver))
			driver += 1


func run(t: TestContext) -> void:
	var lanes := _lanes()
	_lay_street(t, lanes)
	await t.frames(3)
	for i in lanes.size():
		var needs: Array = [_driver(i)] if lanes[i]["driven"] else []
		if not Probe.ready(t, _id(i), needs):
			return
	if not await _place(t, lanes):
		return
	var runs := await _cross(t, lanes)
	for i in lanes.size():
		if lanes[i]["case"] != "flat":
			_judge(t, lanes, i, runs)
	var crashes := t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash")
	t.check(crashes.is_empty(), "a kerb or a seam is no crash (%d posted)" % crashes.size())


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _driver(i: int) -> StringName:
	return StringName("d%d" % i)


func _parking(i: int) -> Vector2:
	return Vector2(200 + 450 * (i % 6), 150 + 420 * int(i / 6.0))


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % COLUMNS, int(i / float(COLUMNS)))


## Every lane `{ kind, speed, case, driven }`: the coasting ones, then the driven ones. A lane at 45
## degrees coasting at 100 would stop before its rear wheels are over, so those are driven only.
func _lanes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: StringName in SPEEDS:
		for speed: float in SPEEDS[kind]:
			for case: String in CASES:
				if speed > DRIVEN or CASES[case][2] == 0.0:
					out.append({ "kind": kind, "speed": speed, "case": case, "driven": false })
		for case: String in CASES:
			out.append({ "kind": kind, "speed": DRIVEN, "case": case, "driven": true })
	return out


## Each lane's floor: one slab, or slabs abutting as a district's do, the floor changing at the
## kerb. A lane at 45 degrees spreads over the plan it crosses.
func _lay_street(t: TestContext, lanes: Array[Dictionary]) -> void:
	for i in lanes.size():
		var case: String = lanes[i]["case"]
		var turned: bool = CASES[case][2] != 0.0
		var corner := _origin(i) + Vector2(0, -250)
		var size := Vector2(3000, 3000) if turned else Vector2(3000, 500)
		var cuts: Array = [0.0, size.x]
		if case.begins_with("seams"):
			cuts = range(int(size.x / SLAB) + 1).map(func(k): return k * SLAB)
		elif case != "flat":
			cuts = [0.0, KERB_AT, size.x]
		for k in cuts.size() - 1:
			var floor_height: float = CASES[case][0] if k == 0 else CASES[case][1]
			if case.begins_with("seams"):
				floor_height = Street.ROAD
			var key := "sidewalk" if floor_height == Street.PAVEMENT else "asphalt"
			var rect := Rect2(corner + Vector2(cuts[k], 0), Vector2(cuts[k + 1] - cuts[k], size.y))
			Street.lay(t, rect, key, "Slab%d_%d" % [i, k])


## Put every vehicle where it starts, and the driven ones' drivers in by the front left door.
func _place(t: TestContext, lanes: Array[Dictionary]) -> bool:
	for i in lanes.size():
		var car := t.vehicle(_id(i)) as Node2D
		var heading: float = CASES[lanes[i]["case"]][2]
		var lead := Street.nose(lanes[i]["kind"], heading)
		car.global_position = _origin(i) + Vector2(KERB_AT - SHORT - lead, 0)
		car.global_rotation = heading
	await t.seconds(1.0)
	for i in lanes.size():
		if lanes[i]["driven"]:
			var car := t.vehicle(_id(i)) as Node2D
			await VehicleRide.place(t, _driver(i), VehicleFrame.stand_point(car, &"front_left"))
			t.puppet(_driver(i)).use()
	var seated := func() -> bool:
		return range(lanes.size()).all(
			func(i): return not lanes[i]["driven"] or t.actor(_driver(i)).use.is_in_vehicle()
		)
	return t.require(await t.until(seated, 8.0), "premise: every driver gets in")


## Set the coasting lanes rolling, drive the others at their pace, and watch each cross. Returns per
## lane `{ start, high, low, slowest, over, speed, rest_low, rest_high, rest_tilt, done }`:
## its height at the start, the highest and lowest it stood, the slowest it went until a moment
## after it was over, the frame its last wheel got over (-1: never), its speed `SETTLE` frames after
## that and how far it strayed from rest and upright from then until `WATCH` frames after.
func _cross(t: TestContext, lanes: Array[Dictionary]) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for i in lanes.size():
		var car := t.vehicle(_id(i))
		runs.append({
			"start": Street.height(car), "high": -INF, "low": INF, "slowest": INF, "over": -1,
			"speed": -1.0, "rest_low": INF, "rest_high": -INF, "rest_tilt": 0.0, "done": false,
			"at": [], "paced": false,
		})
		if not lanes[i]["driven"]:
			var heading: float = CASES[lanes[i]["case"]][2]
			var launch := _launch(lanes[i], heading)
			car.set("linear_velocity", Vector2.RIGHT.rotated(heading) * launch)
	var frame := 0
	while frame < DRIVE_TIME * 60.0 and not runs.all(func(r): return r["done"]):
		frame += 1
		await t.frames(1)
		for i in lanes.size():
			_sample(t, lanes[i], i, runs[i], frame)
	return runs


## How fast a coasting lane is set rolling: the pace its leading wheel meets the kerb at, what
## rolling costs on the way there added.
func _launch(lane: Dictionary, heading: float) -> float:
	var kind: StringName = lane["kind"]
	var gap := Street.nose(kind, heading) - Street.reach(kind, heading, true) + SHORT
	var speed: float = lane["speed"]
	return sqrt(speed * speed + 2.0 * Street.ROLLING * gap / cos(heading))


func _sample(t: TestContext, lane: Dictionary, i: int, run_of: Dictionary, frame: int) -> void:
	var car := t.vehicle(_id(i)) as Node2D
	var speed: float = car.speed()
	if lane["driven"]:
		var throttle := 1.0 if speed < DRIVEN and not run_of["done"] else 0.0
		t.puppet(_driver(i)).drive(throttle, 0.0, false)
	(run_of["at"] as Array).append(speed)
	if run_of["done"]:
		return
	var height := Street.height(car)
	run_of["high"] = maxf(run_of["high"], height)
	run_of["low"] = minf(run_of["low"], height)
	run_of["paced"] = run_of["paced"] or not lane["driven"] or speed >= DRIVEN * 0.9
	if run_of["paced"]:
		run_of["slowest"] = minf(run_of["slowest"], speed)
	var back := Street.reach(lane["kind"], CASES[lane["case"]][2], false)
	if run_of["over"] < 0 and car.global_position.x - _origin(i).x + back > KERB_AT:
		run_of["over"] = frame
	var over: int = run_of["over"]
	if over < 0:
		return
	if frame >= over + SETTLE:
		if run_of["speed"] < 0.0:
			run_of["speed"] = speed
		run_of["rest_low"] = minf(run_of["rest_low"], height)
		run_of["rest_high"] = maxf(run_of["rest_high"], height)
		run_of["rest_tilt"] = maxf(run_of["rest_tilt"], Street.tilt(car))
	run_of["done"] = frame >= over + WATCH


func _what(lane: Dictionary) -> String:
	var how := "driven" if lane["driven"] else "coasting"
	return "the %s %s at %.0f px/s (%s)" % [lane["kind"], how, lane["speed"], lane["case"]]


## The flat lane of the same kind, pace and way of going as lane `i`.
func _control(lanes: Array[Dictionary], i: int) -> int:
	var of: Dictionary = lanes[i]
	for k in lanes.size():
		var lane: Dictionary = lanes[k]
		if (lane["case"] == "flat" and lane["kind"] == of["kind"] and lane["speed"] == of["speed"]
				and lane["driven"] == of["driven"]):
			return k
	return -1


func _judge(t: TestContext, lanes: Array[Dictionary], i: int, runs: Array[Dictionary]) -> void:
	var lane: Dictionary = lanes[i]
	var run_of: Dictionary = runs[i]
	var what := _what(lane)
	var over: int = run_of["over"]
	t.check(over >= 0, "%s gets every wheel over (slowest %.1f px/s)" % [what, run_of["slowest"]])
	if over < 0:
		return
	var from: float = CASES[lane["case"]][0]
	var to: float = CASES[lane["case"]][1]
	var rise: float = run_of["high"] - maxf(from, to)
	t.check(rise <= RISE, "%s is not launched (%.2f px up)" % [what, rise])
	t.check(
		run_of["low"] >= minf(from, to) - 2.0,
		"%s does not sink (%.2f px)" % [what, run_of["low"]],
	)
	_judge_speed(t, lane, run_of, runs[_control(lanes, i)])
	t.check(
		absf(run_of["rest_low"] - to) <= STEADY_HEIGHT and
				absf(run_of["rest_high"] - to) <= STEADY_HEIGHT,
		"%s is steady at its level within a second (%.2f to %.2f against %.1f)"
			% [what, run_of["rest_low"], run_of["rest_high"], to],
	)
	t.check(
		run_of["rest_tilt"] <= STEADY_TILT,
		"%s is level again (%.4f rad)" % [what, run_of["rest_tilt"]],
	)


## A driven lane is never slower than its flat lane was, a coasting one is as fast as it a second
## after the kerb, to within `LOSS` of its pace.
func _judge_speed(
	t: TestContext, lane: Dictionary, run_of: Dictionary, control: Dictionary
) -> void:
	var what := _what(lane)
	var speed: float = lane["speed"]
	if lane["driven"]:
		t.check(
			run_of["slowest"] >= control["slowest"] - speed * LOSS,
			"%s is not slowed (slowest %.1f against %.1f px/s on the flat)"
				% [what, run_of["slowest"], control["slowest"]],
		)
		return
	var beside: Array = control["at"]
	var flat: float = beside[mini(run_of["over"] + SETTLE, beside.size() - 1) - 1]
	t.check(
		run_of["speed"] >= flat - speed * LOSS,
		"%s loses little speed (%.1f px/s against %.1f on the flat)"
			% [what, run_of["speed"], flat],
	)
