extends GameTest
## V13 (#360): a car and a van lean from their own driving: tail down under the engine, nose down
## braking, the body rolling outward in a turn, gently, settling as a body on 2 Hz springs damped
## at half of critical does, and well inside the tilt cap. It costs nothing on the flat: a car and
## a van stop from the same speed in the same distance and turn the same circle as before they
## leaned. With its engine stopped under it, mid-turn or mid-braking, the lean goes as smoothly. On
## road slabs far from the world's origin, each measure from a fresh, level start.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## Each kind's [least, most] lean (degrees) braking or under the engine, and in a hard turn.
const PITCH := { &"car": [0.6, 1.4], &"van": [0.4, 1.2] }
const ROLL := { &"car": [1.0, 2.0], &"van": [0.6, 1.8] }
## The most a level vehicle leans (degrees), and the most its lean changes in one step.
const LEVEL := 0.1
const STEP := 0.35
## The most that step's change may itself change from one to the next: no jump.
const SNAP := 0.15
## The driving each kind is leaning from when its engine stops under it: throttle, steer, pace.
const STALLED := { &"car": [1.0, 1.0, 500.0], &"van": [-1.0, 0.0, 600.0] }
## The pace (px/s) each kind brakes and turns from.
const BRAKE_FROM := { &"car": 800.0, &"van": 600.0 }
const TURN_FROM := { &"car": 500.0, &"van": 400.0 }
## What the driving did before the vehicle leaned: how far (px) each braked to under 20 px/s, and
## where (px from the start) and heading (rad) a second and a half of full lock under full throttle
## left it.
const STOPPED_IN := { &"car": 364.9, &"van": 354.5 }
const TURNED_TO := {
	&"car": [Vector2(939.7, 738.8), 1.047], &"van": [Vector2(788.2, 304.1), 0.574],
}
const PATH_TOLERANCE := 2.0
const HEADING_TOLERANCE := 0.01
const DRIVERS := { &"car": &"c", &"van": &"v" }
const AT := { &"car": Vector2(8000, 8000), &"van": Vector2(8000, 14_000) }


func describe() -> Dictionary:
	return {
		"name": "A vehicle leans when braking and turning",
		"description": "A car and a van squat under the engine, dive under the brakes and roll "
			+ "outward in a turn, settle smoothly, and stop and turn as they did.",
		"tags": ["vehicle", "car", "van", "3d", "drive", "suspension", "tilt", "feel"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2000, 1200), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"car", &"car", Vector2(500, 300))
	s.vehicle(&"van", &"van", Vector2(500, 800))
	s.actor(&"c", &"puppet", Vector2(1500, 300))
	s.actor(&"v", &"puppet", Vector2(1500, 800))


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car", [&"c"]) or not Probe.ready(t, &"van", [&"v"]):
		return
	for kind: StringName in AT:
		Street.lay(t, Rect2(AT[kind] - Vector2(1000, 2500), Vector2(5000, 5000)), "asphalt",
			"Road%s" % kind)
	await t.frames(3)
	for kind: StringName in DRIVERS:
		var v := t.vehicle(kind) as Node2D
		if not t.require(
				await VehicleRide.board_by(t, DRIVERS[kind], v, &"front_left"),
				"a driver gets into the %s" % kind):
			return
	for kind: StringName in DRIVERS:
		await _launch(t, kind)
		await _brake(t, kind)
		for steer: float in [1.0, -1.0]:
			await _turn(t, kind, steer)
		# last: it costs the driver
		await _stall(t, kind)


## Set `kind` down level at its spot, heading east at `pace`, its driver holding `throttle` and
## `steer` from then on.
func _start(t: TestContext, kind: StringName, pace: float, throttle: float, steer: float) -> void:
	t.puppet(DRIVERS[kind]).drive(throttle, steer, false)
	await t.frames(2)
	var v := t.vehicle(kind)
	var lead := TwinSpace.leader_of(v)
	lead.global_transform = Transform3D(Basis(), PlanSpace.lift(AT[kind], Street.ROAD))
	lead.force_update_transform()
	lead.set("angular_velocity", Vector3.ZERO)
	v.set("linear_velocity", Vector2(pace, 0))


## Its pitch (nose up positive) and roll (right side down positive) now, in degrees.
func _lean(t: TestContext, kind: StringName) -> Vector2:
	var v := t.vehicle(kind)
	return Vector2(rad_to_deg(Street.pitch(v)), rad_to_deg(Street.roll(v)))


## The lean at each of the next `count` steps.
func _watch(t: TestContext, kind: StringName, count: int) -> Array[Vector2]:
	var seen: Array[Vector2] = []
	for _frame in count:
		await t.frames(1)
		seen.append(_lean(t, kind))
	return seen


static func _mean(samples: Array[Vector2]) -> Vector2:
	var sum := Vector2.ZERO
	for sample in samples:
		sum += sample
	return sum / samples.size()


## The most the lean changed between two steps.
static func _jerk(samples: Array[Vector2]) -> float:
	var most := 0.0
	for i in range(1, samples.size()):
		most = maxf(most, samples[i].distance_to(samples[i - 1]))
	return most


func _gentle(t: TestContext, what: String, lean: float, bounds: Array) -> void:
	t.check(lean >= bounds[0] and lean <= bounds[1],
		"%s (%.2f deg, %.1f to %.1f)" % [what, lean, bounds[0], bounds[1]])


## Full throttle from rest: the tail goes down.
func _launch(t: TestContext, kind: StringName) -> void:
	await _start(t, kind, 0.0, 1.0, 0.0)
	var seen := await _watch(t, kind, 60)
	var held := _mean(seen.slice(30))
	_gentle(t, "the %s squats under the engine, nose up" % kind, held.x, PITCH[kind])
	t.check(absf(held.y) <= LEVEL, "and does not roll (%.2f deg)" % held.y)
	t.check(_jerk(seen) <= STEP, "and eases into it (%.2f deg a step)" % _jerk(seen))
	t.puppet(DRIVERS[kind]).drive(0.0, 0.0, false)


## Braked from speed to a crawl: the nose dives, and back on its springs it comes level, past level
## a little first, within a second.
func _brake(t: TestContext, kind: StringName) -> void:
	await _start(t, kind, BRAKE_FROM[kind], -1.0, 0.0)
	var v := t.vehicle(kind) as Node2D
	var seen: Array[Vector2] = []
	while v.call(&"speed") > 20.0 and seen.size() < 180:
		await t.frames(1)
		seen.append(_lean(t, kind))
	var stopped := v.global_position.distance_to(AT[kind])
	t.puppet(DRIVERS[kind]).drive(0.0, 0.0, false)
	var after := await _watch(t, kind, 75)
	var held := _mean(seen.slice(seen.size() - 20))
	_gentle(t, "the %s dives under the brakes, nose down" % kind, -held.x, PITCH[kind])
	var deepest := 0.0
	for sample in seen + after:
		deepest = minf(deepest, sample.x)
	t.check(-deepest <= float(PITCH[kind][1]) + 0.3,
		"and never far past it (%.2f deg)" % -deepest)
	var back := 0.0
	var at := 0
	for i in after.size():
		if after[i].x > back:
			back = after[i].x
			at = i
	var share := back / maxf(-held.x, 0.01)
	t.check(share > 0.05 and share < 0.35 and at >= 10 and at <= 28,
		"let go, it swings a little past level and back, as 2 Hz damped at half does "
		+ "(%.0f%% of the dive, after %d steps)" % [share * 100.0, at])
	t.check(after.slice(60).all(func(s: Vector2) -> bool: return s.length() <= LEVEL),
		"and stands level within a second (%s)" % after[60])
	t.check(_jerk(seen + after) <= STEP, "without a snap (%.2f deg a step)" % _jerk(seen + after))
	t.expect_near(stopped, STOPPED_IN[kind], PATH_TOLERANCE,
		"the %s stops in the distance it did" % kind)


## Full lock at speed: the body rolls toward the outside of the turn.
func _turn(t: TestContext, kind: StringName, steer: float) -> void:
	await _start(t, kind, TURN_FROM[kind], 1.0, steer)
	var v := t.vehicle(kind) as Node2D
	var seen := await _watch(t, kind, 90)
	var held := _mean(seen.slice(40))
	var side := "right" if steer > 0.0 else "left"
	# turning right, outward is to its left: the left side goes down, the right comes up
	_gentle(t, "turning %s the %s rolls outward" % [side, kind], -held.y * steer, ROLL[kind])
	if steer < 0.0:
		return  # the steering was still turned the other way as it started
	var to := v.global_position - (AT[kind] as Vector2)
	var want: Array = TURNED_TO[kind]
	t.check(to.distance_to(want[0]) <= PATH_TOLERANCE
			and absf(angle_difference(v.global_rotation, want[1])) <= HEADING_TOLERANCE,
		"and turns the circle it did (%.1f px, %.3f rad off)"
			% [to.distance_to(want[0]), absf(angle_difference(v.global_rotation, want[1]))])


## The engine stops under a leaning, rolling vehicle (its driver killed at the wheel): it comes
## level without a jump and rolls on.
func _stall(t: TestContext, kind: StringName) -> void:
	var from: Array = STALLED[kind]
	await _start(t, kind, from[2], from[0], from[1])
	var v := t.vehicle(kind) as Node2D
	var seen := await _watch(t, kind, 40)
	var leaning := seen[-1].length()
	t.actor(DRIVERS[kind]).health.take_damage(1.0e6)
	var after := await _watch(t, kind, 75)
	if not t.require(
			leaning >= 0.5 and not v.call(&"engine_state")["running"] and v.call(&"speed") > 20.0,
			"premise: the %s leans %.2f deg as its engine stops, still rolling" % [kind, leaning]):
		return
	seen = seen.slice(20) + after
	var snap := 0.0
	for i in range(2, seen.size()):
		snap = maxf(snap, (seen[i] - seen[i - 1]).distance_to(seen[i - 1] - seen[i - 2]))
	t.check(_jerk(seen) <= STEP and snap <= SNAP,
		"stalled, the %s comes off its lean with no jump (%.2f deg a step, changing by %.2f)"
			% [kind, _jerk(seen), snap])
	t.check(after.slice(60).all(func(s: Vector2) -> bool: return s.length() <= LEVEL),
		"and stands level within a second (%s)" % after[60])
