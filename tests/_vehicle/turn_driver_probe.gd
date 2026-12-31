extends RefCounted
## A driver for the turn tests (not a test): the line it takes through a turn of
## `junction_probe.gd` and the keys it holds to follow it from where the vehicle actually is.
## The line is the rear axle's: its own lane, an ease to where the arc starts, the arc, and straight
## on. The driver takes the most natural line that clears the sidewalks by
## `MARGIN`: the least out of its lane and the tightest arc.

const Junctions := preload("res://tests/_vehicle/junction_probe.gd")
## The speed it holds, px/s.
const SPEED := 100.0
## Its own lane's middle, this far right of the driving lanes' middle line: the spec gives 340 px of
## driving width, two lanes of 170.
const LANE := 85.0
## The offsets right of that line it may approach and leave on, the natural first.
const OFFSETS := [85.0, 40.0, 0.0, -40.0, -85.0]
## What the line clears the sidewalks by, px, where it can.
const MARGIN := 12.0
## The lengths (px) of the run before the junction, of the ease to the arc's offset, and of the
## least run after the arc.
const LEAD_IN := 540.0
const EASE := 180.0
const LEAD_OUT := 260.0
## The path's points are this far apart, px.
const STEP := 8.0


## The line through `turn` for a `kind`: `a` and `b` the offsets it approaches and leaves on, `r`
## the arc's radius, `clear` what it clears by if followed exactly.
static func plan(
	town: Junctions.Town,
	turn: Junctions.Turn,
	kind: StringName,
	margin := MARGIN,
) -> Line:
	var tightest := tightest_radius(kind)
	var choices: Array = []
	for a: float in OFFSETS:
		for b: float in OFFSETS:
			for r: float in [tightest, tightest + 35.0, tightest + 90.0, tightest + 170.0]:
				choices.append([(LANE - a) + (LANE - b) + (r - tightest) * 0.3, a, b, r])
	choices.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var walks := town.walks_by(turn.area)
	var best: Line = null
	for choice: Array in choices:
		var line := build(turn, Vector2(choice[1], choice[2]), choice[3], tightest)
		line.clear = _clear(town, walks, line, kind, -INF if best == null else best.clear)
		if best == null or line.clear > best.clear:
			best = line
		if best.clear >= margin:
			break
	return best


## The radius (px) of the tightest circle a `kind`'s rear axle is steered round.
static func tightest_radius(kind: StringName) -> float:
	var row: Dictionary = VehicleConfig.kinds[kind]
	var base: float = float(row["axle_front"]) - float(row["axle_rear"])
	return base / tan(float(row["steer_angle"]) * 0.97)


## The line of `turn` approaching at offset `offsets.x`, turning on radius `r` and leaving at
## offset `offsets.y`, for a vehicle whose tightest circle has radius `tightest`. It starts out
## `lane` right of the driving lanes' middle line.
static func build(
	turn: Junctions.Turn,
	offsets: Vector2,
	r: float,
	tightest: float,
	lane := LANE,
) -> Line:
	var line := Line.new()
	line.a = offsets.x
	line.b = offsets.y
	line.r = r
	var h_in := turn.h_in
	var h_out := turn.h_out
	# Where the two lines of the rear axle cross.
	var r_in := h_in.rotated(PI * 0.5).round()
	var r_out := h_out.rotated(PI * 0.5).round()
	var across_in := turn.a_centre.dot(r_in) + line.a
	var across_out := turn.b_centre.dot(r_out) + line.b
	var cross := r_in * across_in + r_out * across_out
	_approach(line, turn, cross - h_in * r, tightest, lane)
	_arc(line, turn, cross - h_in * r + h_out * r)
	_leave(line, turn, cross + h_out * r)
	return line


## The run up to `t_in`, where the arc starts: along offset `lane`, then an ease to the arc's
## offset.
static func _approach(
	line: Line,
	turn: Junctions.Turn,
	t_in: Vector2,
	tightest: float,
	lane: float,
) -> void:
	var h_in := turn.h_in
	var r_in := h_in.rotated(PI * 0.5).round()
	var near := turn.area.get_center().dot(h_in) - absf(turn.area.size.dot(h_in)) * 0.5
	# An ease the wheels can follow: its sharpest bend (six times the offset over its length
	# squared) no tighter than full lock, with room to spare.
	var run := maxf(EASE, 1.2 * sqrt(6.0 * absf(lane - line.a) * tightest))
	var at := -maxf(t_in.dot(h_in) - (near - LEAD_IN), run + STEP)
	while at < -0.01:
		var side := lerpf(line.a, lane, smoothstep(0.0, 1.0, clampf(-at / run, 0.0, 1.0)))
		line.points.append(t_in + h_in * at + r_in * (side - line.a))
		at += STEP
	line.turns_from = line.points.size()


## The quarter circle about `middle`.
static func _arc(line: Line, turn: Junctions.Turn, middle: Vector2) -> void:
	var sweep := signf(turn.h_in.cross(turn.h_out)) * PI * 0.5
	var count := ceili(line.r * PI * 0.5 / STEP)
	for n in count:
		var spoke := -turn.h_out * line.r
		line.points.append(middle + spoke.rotated(sweep * n / float(count)))
	line.turns_to = line.points.size()


## The straight run from `t_out`, where the arc ends: far enough past the junction that the whole
## body is out of it. No swing back into its lane: the nose would go out past the kerb it came near.
static func _leave(line: Line, turn: Junctions.Turn, t_out: Vector2) -> void:
	var h_out := turn.h_out
	var edge := turn.area.get_center().dot(h_out) + absf(turn.area.size.dot(h_out)) * 0.5
	var run := maxf(LEAD_OUT, edge - t_out.dot(h_out) + LEAD_OUT * 0.5)
	var at := 0.0
	while at < run:
		line.points.append(t_out + h_out * at)
		at += STEP


## What `line` clears by, followed exactly; stops early once no better than `beat`.
static func _clear(
	town: Junctions.Town,
	walks: Array,
	line: Line,
	kind: StringName,
	beat: float,
) -> float:
	var ahead: float = -float(VehicleConfig.kinds[kind]["axle_rear"])
	var best := Junctions.NEAR
	var from := maxi(line.turns_from - 30, 0)
	var to := mini(line.turns_to + 30, line.points.size() - 1)
	for i in range(from, to, 2):
		var forward := (line.points[i + 1] - line.points[i]).normalized()
		var corners := Junctions.body(kind, line.points[i] + forward * ahead, forward)
		best = minf(best, Junctions.clearance(town, walks, corners))
		if best <= beat:
			break
	return best


## Hold the keys (puppet `driver`) that keep vehicle `v` on `line`. Whether it has reached the end.
static func steer(driver: Node, v: Node2D, line: Line) -> bool:
	var forward := v.global_transform.x.normalized()
	var axle: Vector2 = v.global_position + forward * float(v.get("row")["axle_rear"])
	var i := _nearest(line, axle)
	if i >= line.points.size() - 2:
		driver.drive(0.0, 0.0, false)
		return true
	var key := _wheel(v, line, axle)
	var throttle := clampf((SPEED - v.speed()) * 0.05 + 0.03, 0.0, sqrt(1.0 - key * key))
	driver.drive(throttle, key, false)
	return false


## The steering key that brings the rear `axle` of `v` back onto `line` and along it.
static func _wheel(v: Node2D, line: Line, axle: Vector2) -> float:
	var row: Dictionary = v.get("row")
	var i := line.at
	var tangent := (line.points[i + 1] - line.points[i]).normalized()
	var off := (axle - line.points[i]).dot(tangent.rotated(PI * 0.5))
	var heading := tangent.angle_to(v.global_transform.x.normalized())
	var curve := _bend(line, mini(i + 2, line.points.size() - 2)) - off * 0.0005 - heading * 0.025
	var base: float = float(row["axle_front"]) - float(row["axle_rear"])
	return clampf(atan(base * curve) / float(row["steer_angle"]), -0.99, 0.99)


## The point of `line` the rear `axle` has come to.
static func _nearest(line: Line, axle: Vector2) -> int:
	var i := line.at
	while (
		i < line.points.size() - 1
		and axle.distance_to(line.points[i + 1]) <= axle.distance_to(line.points[i])
	):
		i += 1
	line.at = i
	return i


## The line's curve (rad/px, + = to the right) at point `i`, a little ahead of the vehicle: the
## wheel takes a moment to get there.
static func _bend(line: Line, i: int) -> float:
	var into := line.points[i] - line.points[i - 1]
	return into.angle_to(line.points[i + 1] - line.points[i]) / STEP


## Where a vehicle of `kind` starts `line`: `[position, rotation]`.
static func start(line: Line, kind: StringName) -> Array:
	var forward := (line.points[1] - line.points[0]).normalized()
	var ahead: float = -float(VehicleConfig.kinds[kind]["axle_rear"])
	return [line.points[0] + forward * ahead, forward.angle()]


class Line:
	var points := PackedVector2Array()
	## The indexes the arc runs between.
	var turns_from := 0
	var turns_to := 0
	var a := 0.0
	var b := 0.0
	var r := 0.0
	var clear := 0.0
	## The point the vehicle is nearest now.
	var at := 0
