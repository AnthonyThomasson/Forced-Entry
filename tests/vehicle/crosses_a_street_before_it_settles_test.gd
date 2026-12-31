extends GameTest
## V13 (#360): a car and a van cross a street: off the pavement, down the 3 px kerb into the road
## and up the other side before they have settled from the first. Roads 150 to 450 px wide, from
## 100 px/s to top speed, straight across and at 10, 70 and 80 degrees off it (from nearly straight
## to nearly along the kerb). None is stopped or launched, none loses much more speed than on one
## level slab, the hull meets neither floor nor kerb, and each is steady within a second of its last
## wheel being up. A lane at 100 px/s is driven; the faster ones coast, set rolling so fast that
## their leading wheel meets the first kerb at the lane's pace. A few are braked hard all the way,
## the body diving as it meets the kerbs: they keep the same limits, against a lane braked on the
## level, are steady within a second of stopping, and the physics engine reports their hulls
## touching nothing. Far from the world's origin.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## Each crossing: kind, pace (px/s), road width (px), heading off straight across (degrees). Picked
## for what they catch: the narrowest road at every kind of pace (both kerbs under the body at
## once), wider ones, and the slants, where the wheels drop and climb one at a time.
const CROSSINGS := [
	[&"car", 100.0, 150.0, 0.0],
	[&"car", 500.0, 150.0, 0.0],
	[&"car", 1280.0, 150.0, 0.0],
	[&"car", 500.0, 300.0, 0.0],
	[&"car", 1280.0, 450.0, 0.0],
	[&"van", 100.0, 150.0, 0.0],
	[&"van", 500.0, 300.0, 0.0],
	[&"van", 880.0, 150.0, 0.0],
	[&"car", 500.0, 150.0, 10.0],
	[&"van", 880.0, 450.0, 10.0],
	[&"car", 100.0, 150.0, 70.0],
	[&"car", 500.0, 150.0, 70.0],
	[&"van", 500.0, 300.0, 70.0],
	[&"car", 1280.0, 450.0, 70.0],
	[&"car", 100.0, 150.0, 80.0],
	[&"van", 500.0, 150.0, 80.0],
	[&"car", 1280.0, 150.0, 80.0],
	[&"car", 880.0, 150.0, 0.0, true],
	[&"car", 1280.0, 300.0, 0.0, true],
	[&"car", 880.0, 150.0, 10.0, true],
	[&"van", 880.0, 150.0, 0.0, true],
	[&"van", 880.0, 300.0, 10.0, true],
]
## A braked lane lets off below this pace (px/s), before the brakes would reverse it.
const STOPPED := 20.0
## A lane this slow is driven, the engine holding its pace.
const DRIVEN := 100.0
## The most a vehicle may rise over the pavement or sink under the road (px), and lose of its speed
## beyond what one level slab costs.
const RISE := 9.0
const SINK := 2.0
const LOSS := 0.05
## Steady means this near the pavement it rests on (px) and this near upright (rad), from this long
## (frames) after the last wheel is up until this long after.
const STEADY_HEIGHT := 0.25
const STEADY_TILT := 0.006
const SETTLE := 60
const WATCH := 90
## The first kerb is this far (px) along a lane, the leading wheel started this far short of it, and
## this much pavement runs on past the second.
const KERB_AT := 600.0
const SHORT := 20.0
const RUNOUT := 2400.0
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 5000)
const COLUMNS := 8
## The most the longest lane may take (s).
const DRIVE_TIME := 24.0


func describe() -> Dictionary:
	return {
		"name": "Vehicles cross a street before they settle",
		"description": "Cars and vans go down into a road 150 to 450 px wide and up the other "
			+ "side, 100 px/s to top speed, straight and at a slant: none is stopped or launched, "
			+ "loses much speed or touches a kerb, and each is steady within a second.",
		"tags": ["vehicle", "car", "van", "3d", "kerb", "street", "suspension"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 4000), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var lanes := _lanes()
	var driver := 0
	for i in lanes.size():
		# parked near the origin until the street is laid
		s.vehicle(_id(i), lanes[i]["kind"], Vector2(200 + 450 * (i % 6), 150 + 420 * int(i / 6.0)))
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
		if not lanes[i]["flat"]:
			_judge(t, lanes[i], runs[i], runs[lanes[i]["control"]])
	var crashes := t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash")
	t.check(crashes.is_empty(), "a kerb is no crash (%d posted)" % crashes.size())


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _driver(i: int) -> StringName:
	return StringName("d%d" % i)


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % COLUMNS, int(i / float(COLUMNS)))


## Every lane `{ kind, speed, width, heading, braked, driven, flat, control }`: the crossings, then
## one level lane of each kind, pace, heading and braking among them (`control` its place in the
## list). A braked or slow lane has a driver.
func _lanes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var flats := {}
	for crossing: Array in CROSSINGS:
		var braked := crossing.size() > 4
		out.append({
			"kind": crossing[0], "speed": crossing[1], "width": crossing[2],
			"heading": deg_to_rad(crossing[3]), "braked": braked,
			"driven": crossing[1] <= DRIVEN or braked, "flat": false,
		})
	for i in CROSSINGS.size():
		var key := [out[i]["kind"], out[i]["speed"], out[i]["heading"], out[i]["braked"]]
		if not flats.has(key):
			flats[key] = out.size()
			var flat: Dictionary = out[i].duplicate()
			flat["flat"] = true
			out.append(flat)
		out[i]["control"] = flats[key]
	return out


## Pavement, road and pavement again under each crossing; one slab of pavement under a level lane.
func _lay_street(t: TestContext, lanes: Array[Dictionary]) -> void:
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var up: float = KERB_AT + lane["width"]
		var end: float = up + RUNOUT
		# a slanted lane spreads down the plan it crosses
		var deep := minf((end - KERB_AT) * tan(lane["heading"]), 3600.0) + 800.0
		var corner := _origin(i) + Vector2(0, -300)
		var cuts: Array = [0.0, end] if lane["flat"] else [0.0, KERB_AT, up, end]
		for k in cuts.size() - 1:
			var key := "asphalt" if k == 1 else "sidewalk"
			var rect := Rect2(corner + Vector2(cuts[k], 0), Vector2(cuts[k + 1] - cuts[k], deep))
			Street.lay(t, rect, key, "Slab%d_%d" % [i, k])


## Put every vehicle where it starts, and the driven ones' drivers in by the front left door.
func _place(t: TestContext, lanes: Array[Dictionary]) -> bool:
	for i in lanes.size():
		var car := t.vehicle(_id(i)) as Node2D
		var lead := Street.reach(lanes[i]["kind"], lanes[i]["heading"], true)
		car.global_position = _origin(i) + Vector2(KERB_AT - SHORT - lead, 0)
		car.global_rotation = lanes[i]["heading"]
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


## Set every lane rolling and watch it cross. Returns per lane `{ high, low, slowest, up, up_speed,
## over, speed, rest_low, rest_high, rest_tilt, dropped, touched, done, at }`: the highest and
## lowest it stood, the slowest it went, the frame its last wheel was up the far kerb (-1: never)
## and its speed then, the frame it was also done braking (`over`), its speed `SETTLE` frames after
## that, how far it strayed from rest and upright from then until `WATCH` frames after, whether a
## wheel read the road, whether the hull met a floor, the steps a braked one's hull was in contact
## (`met`), and its speed by frame.
func _cross(t: TestContext, lanes: Array[Dictionary]) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for i in lanes.size():
		runs.append({
			"high": -INF, "low": INF, "slowest": INF, "up": -1, "up_speed": -1.0, "over": -1,
			"speed": -1.0, "rest_low": INF,
			"rest_high": -INF, "rest_tilt": 0.0, "dropped": false, "touched": false, "done": false,
			"met": 0, "at": [],
		})
		var lane: Dictionary = lanes[i]
		var pace: float = lane["speed"]
		if not lane["driven"] or lane["braked"]:
			pace = sqrt(pace * pace + 2.0 * Street.ROLLING * SHORT / cos(lane["heading"]))
		if lane["braked"]:
			_report_contacts(t.vehicle(_id(i)))
		t.vehicle(_id(i)).set("linear_velocity", Vector2.RIGHT.rotated(lane["heading"]) * pace)
	var frame := 0
	while frame < DRIVE_TIME * 60.0 and not runs.all(func(r): return r["done"]):
		frame += 1
		await t.frames(1)
		for i in lanes.size():
			_sample(t, lanes[i], i, runs[i], frame)
	return runs


func _sample(t: TestContext, lane: Dictionary, i: int, run_of: Dictionary, frame: int) -> void:
	var car := t.vehicle(_id(i)) as Node2D
	var speed: float = car.speed()
	_steer(t, lane, i, run_of, speed)
	(run_of["at"] as Array).append(speed)
	if run_of["done"]:
		return
	var height := Street.height(car)
	run_of["high"] = maxf(run_of["high"], height)
	run_of["low"] = minf(run_of["low"], height)
	run_of["slowest"] = minf(run_of["slowest"], speed)
	run_of["touched"] = run_of["touched"] or not Street.clear_of_floors(t, car)
	run_of["dropped"] = run_of["dropped"] or _in_the_road(car)
	run_of["met"] += int(lane["braked"] and _in_contact(car))
	var back := Street.reach(lane["kind"], lane["heading"], false)
	var up: float = KERB_AT + lane["width"]
	if run_of["up"] < 0 and car.global_position.x - _origin(i).x + back > up:
		run_of["up"] = frame
		run_of["up_speed"] = speed
	if (run_of["over"] < 0 and run_of["up"] >= 0
			and (not lane["braked"] or run_of.get("let_off", false))):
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
	if run_of["done"]:
		car.set("linear_velocity", Vector2.ZERO)  # out of the other lanes' way


## What lane `i`'s driver does this step: brakes hard until nearly stopped, or holds the lane's
## pace with the engine.
func _steer(
	t: TestContext, lane: Dictionary, i: int, run_of: Dictionary, speed: float
) -> void:
	if lane["braked"]:
		# once let off it stays let off
		run_of["let_off"] = run_of.get("let_off", false) or speed < STOPPED
		t.puppet(_driver(i)).drive(0.0 if run_of["let_off"] else -1.0, 0.0, false)
	elif lane["driven"]:
		var throttle := 1.0 if speed < lane["speed"] and not run_of["done"] else 0.0
		t.puppet(_driver(i)).drive(throttle, 0.0, false)


## Have the vehicle's 3D body report what its hull touches.
static func _report_contacts(vehicle: Node) -> void:
	var lead := TwinSpace.leader_of(vehicle) as RigidBody3D
	lead.contact_monitor = true
	lead.max_contacts_reported = 8


static func _in_contact(vehicle: Node) -> bool:
	var lead := TwinSpace.leader_of(vehicle) as RigidBody3D
	return not lead.get_colliding_bodies().is_empty()


## Whether any of its wheels reads the road under it.
func _in_the_road(car: Node2D) -> bool:
	var suspension := Street.suspension(car)
	if suspension == null:
		return false
	var ground: PackedFloat64Array = suspension.get(&"ground")
	return Array(ground).any(func(under: float) -> bool: return under < Street.PAVEMENT - 1.0)


func _judge(t: TestContext, lane: Dictionary, run_of: Dictionary, control: Dictionary) -> void:
	var what := "the %s at %.0f px/s across a %.0f px road at %.0f deg%s" % [
		lane["kind"], lane["speed"], lane["width"], rad_to_deg(lane["heading"]),
		" braking" if lane["braked"] else "",
	]
	var over: int = run_of["over"]
	t.check(over >= 0, "%s gets every wheel up (slowest %.1f px/s)" % [what, run_of["slowest"]])
	if over < 0:
		return
	t.check(run_of["dropped"], "premise: %s puts a wheel in the road" % what)
	t.check(run_of["high"] - Street.PAVEMENT <= RISE, "%s is not launched (%.2f px up)"
		% [what, run_of["high"]])
	t.check(run_of["low"] >= Street.ROAD - SINK, "%s does not sink (%.2f px)"
		% [what, run_of["low"]])
	t.check(not run_of["touched"], "%s keeps its hull off the floors and kerbs" % what)
	if lane["braked"]:
		t.check(
			run_of["met"] == 0,
			"%s touches nothing (%d steps of contact)" % [what, run_of["met"]],
		)
	_judge_speed(t, what, lane, run_of, control)
	t.check(
		absf(run_of["rest_low"] - Street.PAVEMENT) <= STEADY_HEIGHT
				and absf(run_of["rest_high"] - Street.PAVEMENT) <= STEADY_HEIGHT,
		"%s is steady on the pavement within a second (%.2f to %.2f)"
			% [what, run_of["rest_low"], run_of["rest_high"]],
	)
	t.check(run_of["rest_tilt"] <= STEADY_TILT, "%s is level again (%.4f rad)"
		% [what, run_of["rest_tilt"]])


## A driven lane is never slower than its level lane was, a coasting one is as fast as it a second
## after the far kerb, to within `LOSS` of its pace.
func _judge_speed(
	t: TestContext, what: String, lane: Dictionary, run_of: Dictionary, control: Dictionary
) -> void:
	var speed: float = lane["speed"]
	var beside: Array = control["at"]
	if lane["braked"]:
		var braking: float = beside[run_of["up"] - 1]
		t.check(run_of["up_speed"] >= braking - speed * LOSS,
			"%s loses little speed (%.1f px/s against %.1f braking on the level)"
				% [what, run_of["up_speed"], braking])
		return
	if lane["driven"]:
		var slowest: float = beside.slice(0, run_of["over"] + SETTLE).min()
		t.check(run_of["slowest"] >= slowest - speed * LOSS,
			"%s is not slowed (slowest %.1f against %.1f px/s on the level)"
				% [what, run_of["slowest"], slowest])
		return
	var level: float = beside[mini(run_of["over"] + SETTLE, beside.size()) - 1]
	t.check(run_of["speed"] >= level - speed * LOSS,
		"%s loses little speed (%.1f px/s against %.1f on the level)"
			% [what, run_of["speed"], level])
