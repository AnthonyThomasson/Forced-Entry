extends RefCounted
## The turn tests' fleet (not a test): a few cars and vans, each with a seated puppet, moved from
## one junction to the next and driven through it by `turn_driver_probe.gd`, several at once where
## their ways stay apart. What each turn came near is measured every physics frame.

const Junctions := preload("res://tests/_vehicle/junction_probe.gd")
const Driver := preload("res://tests/_vehicle/turn_driver_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const KINDS: Array[StringName] = [&"car", &"van"]
## Where the fleet waits until a district is read, and how far apart.
const YARD := Vector2(-20_000.0, -20_000.0)
const APART := 500.0
## The longest a turn may take, s.
const PATIENCE := 24.0
## A vehicle slower than this (px/s) for this long (frames) is stuck: its turn is over.
const STUCK_SPEED := 20.0
const STUCK_FRAMES := 90
## A body this near (px) something solid touches it.
const TOUCH := 1.0


## `each` vehicles of each kind, and a puppet for each.
static func declare(s: TestSetup, each: int) -> void:
	for k in KINDS.size():
		for n in each:
			var at := YARD + Vector2(k, n) * APART
			s.vehicle(StringName("%s%d" % [KINDS[k], n]), KINDS[k], at)
			s.actor(StringName("%s%d_driver" % [KINDS[k], n]), &"puppet", at + Vector2(0, 200))


## Seat every puppet at its wheel. Whether all got there.
static func board(t: TestContext, each: int) -> bool:
	var ids: Array = []
	for kind: StringName in KINDS:
		for n in each:
			var id := StringName("%s%d_driver" % [kind, n])
			var v: Node2D = t.vehicle(StringName("%s%d" % [kind, n]))
			t.actor(id).global_position = VehicleFrame.stand_point(v, &"front_left")
			ids.append(id)
	await t.frames(3)
	for id: StringName in ids:
		t.puppet(id).use()
	return await t.until(
		func() -> bool:
			return ids.all(func(id: StringName) -> bool: return t.actor(id).use.is_in_vehicle()),
		8.0,
	)


## A turn to drive: in `town`, by a `kind`, on `line` (the driver's own choice when null).
static func job(
	town: Junctions.Town,
	turn: Junctions.Turn,
	kind: StringName,
	line: Driver.Line = null,
) -> Job:
	var out := Job.new()
	out.town = town
	out.turn = turn
	out.kind = kind
	out.line = line
	return out


## Drive every job of `jobs`, filling in what each came near.
static func drive(t: TestContext, jobs: Array, each: int) -> void:
	var waiting := jobs.duplicate()
	var free := {}
	for kind: StringName in KINDS:
		free[kind] = []
		for n in each:
			free[kind].append(n)
	var active: Array = []
	while not (waiting.is_empty() and active.is_empty()):
		var i := 0
		while i < waiting.size():
			var next: Job = waiting[i]
			if free[next.kind].is_empty() or not _open(next, active):
				i += 1
				continue
			waiting.remove_at(i)
			_set_off(t, next, free[next.kind].pop_back())
			active.append(next)
		await t.frames(1)
		for n in range(active.size() - 1, -1, -1):
			var going: Job = active[n]
			if _tick(t, going):
				active.remove_at(n)
				free[going.kind].append(going.seat.slot)
				_put_away(going)


## Whether `next`'s way keeps off every active one's (its line is planned here if it has none).
static func _open(next: Job, active: Array) -> bool:
	if next.line == null:
		next.line = Driver.plan(next.town, next.turn, next.kind)
	if not next.area.has_area():
		next.area = Rect2(next.line.points[0], Vector2.ZERO)
		for p in next.line.points:
			next.area = next.area.expand(p)
		next.area = next.area.grow(170.0)
	return not active.any(func(other: Job) -> bool: return other.area.intersects(next.area))


## Put the `job_.kind` vehicle in `slot` and its puppet at the start of `job_`'s line, at rest.
static func _set_off(t: TestContext, job_: Job, slot: int) -> void:
	job_.seat.slot = slot
	job_.seat.v = t.vehicle(StringName("%s%d" % [job_.kind, slot]))
	job_.seat.driver = t.puppet(StringName("%s%d_driver" % [job_.kind, slot]))
	job_.seat.character = t.actor(StringName("%s%d_driver" % [job_.kind, slot]))
	job_.seat.driver.drive(0.0, 0.0, false)
	var at := Driver.start(job_.line, job_.kind)
	job_.seat.v.global_position = at[0]
	job_.seat.v.global_rotation = at[1]
	job_.seat.v.linear_velocity = Vector2.ZERO
	job_.seat.v.angular_velocity = 0.0
	job_.line.at = 0
	job_.since = t.time
	job_.walks = job_.town.walks_by(job_.turn.area)


## One frame of `going`: hold its keys and measure. Whether it is over.
static func _tick(t: TestContext, going: Job) -> bool:
	going.ticks += 1
	# The twin space takes a moment to set the body where it was put, and the wheels to centre.
	if going.ticks <= TwinSpace.PARK_SPREAD + 12:
		if going.ticks < TwinSpace.PARK_SPREAD + 2:
			going.seat.v.linear_velocity = Vector2.ZERO
			going.seat.v.angular_velocity = 0.0
		going.seat.driver.drive(0.0, 0.0, false)
		return false
	var done := Driver.steer(going.seat.driver, going.seat.v, going.line)
	_measure(going)
	if done:
		going.got.arrived = true
		_settle(going)
		return true
	going.stuck = going.stuck + 1 if going.seat.v.speed() < STUCK_SPEED else 0
	# The first frames are its start from rest.
	var stuck := going.ticks > STUCK_FRAMES and going.stuck > STUCK_FRAMES
	return stuck or t.time - going.since > PATIENCE or going.got.clear < -40.0


static func _measure(going: Job) -> void:
	var v: Node2D = going.seat.v
	var corners := Junctions.body(going.kind, v.global_position, v.global_transform.x.normalized())
	var clear := Junctions.clearance(going.town, going.walks, corners)
	if clear < going.got.clear:
		going.got.clear = clear
		going.got.clear_at = v.global_position
	going.got.top_speed = maxf(going.got.top_speed, v.speed())
	if is_inf(going.got.start_clear):
		going.got.start_clear = clear
	if clear < 0.0 and is_inf(going.got.over_gap):
		going.got.over_speed = v.speed()
		going.got.over_gap = _corner_gap(going.turn.area, corners)
	if going.line.at >= going.line.turns_from and going.line.at < going.line.turns_to:
		going.got.arc_speeds += v.speed()
		going.got.arc_ticks += 1
	_touches(going, corners)


## How near (px) the body `corners` are to a corner of the junction `area`: 0 with one under it.
static func _corner_gap(area: Rect2, corners: PackedVector2Array) -> float:
	var best := INF
	var ends := [area.position, area.end]
	ends.append_array([Vector2(area.end.x, area.position.y), Vector2(area.position.x, area.end.y)])
	for point: Vector2 in ends:
		if Geometry2D.is_point_in_polygon(point, corners):
			return 0.0
		for i in 4:
			var near := Geometry2D.get_closest_point_to_segment(
				point, corners[i], corners[(i + 1) % 4]
			)
			best = minf(best, point.distance_to(near))
	return best


## Note every solid thing the body is against.
static func _touches(going: Job, corners: PackedVector2Array) -> void:
	var points := PackedVector3Array()
	for c in corners:
		points.append(PlanSpace.lift(c, 6.0))
		points.append(PlanSpace.lift(c, 40.0))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.margin = TOUCH
	query.collision_mask = PhysicsLayers.TWIN_BLOCKS
	query.exclude = [TwinSpace.leader_of(going.seat.v).get_rid()]
	for found: Dictionary in TwinSpace.space_of(going.seat.v).intersect_shape(query, 8):
		var other := TwinSpace.owner_of(found["collider"])
		if other != going.seat.v and other != going.seat.character:
			var name_ := str(other.get_path()) if other != null else str(found["collider"])
			going.got.touched[name_] = true


## Where the vehicle ended: how far its heading is off the exit's, and whether its body is wholly
## on the exit arm, past the junction.
static func _settle(going: Job) -> void:
	var turn: Junctions.Turn = going.turn
	var forward: Vector2 = going.seat.v.global_transform.x.normalized()
	going.got.askew = rad_to_deg(absf(forward.angle_to(turn.h_out)))
	var out := (
		turn.area.get_center().dot(turn.h_out) + absf(turn.area.size.dot(turn.h_out)) * 0.5
	)
	var across := turn.h_out.orthogonal().abs()
	going.got.on_arm = Array(Junctions.body(going.kind, going.seat.v.global_position, forward)).all(
		func(c: Vector2) -> bool:
			var at := c.dot(across)
			return c.dot(turn.h_out) > out and at > turn.b_edges.x and at < turn.b_edges.y,
	)


## Out of every other turn's way, to the yard.
static func _put_away(job_: Job) -> void:
	job_.seat.driver.drive(0.0, 0.0, false)
	job_.seat.v.global_position = YARD + Vector2(KINDS.find(job_.kind), job_.seat.slot) * APART
	job_.seat.v.linear_velocity = Vector2.ZERO
	job_.seat.v.angular_velocity = 0.0


class Job:
	var town: Junctions.Town
	var turn: Junctions.Turn
	var kind: StringName
	var line: Driver.Line
	## The ground its way takes up.
	var area: Rect2
	## The sidewalks near it.
	var walks: Array
	## When it set off (s), and the frames since.
	var since := 0.0
	var ticks := 0
	var stuck := 0
	var seat := Seat.new()
	var got := Got.new()

	func report() -> String:
		return (
			"%s %s, %s: cleared %.1f px at %s, %.0f px/s through the arc, reached the end %s, "
			+ "on the exit arm %s, "
			+ "%.1f deg off its heading, touched %s"
		) % [
			kind, Junctions.shape_of(turn), turn.label(), got.clear, got.clear_at.round(),
			got.arc_speed(), got.arrived, got.on_arm, got.askew, got.touched.keys(),
		]


## The vehicle of the fleet that drives a job, and who is at its wheel.
class Seat:
	var slot := 0
	var v: Node2D
	var driver: Node
	var character: Node


## What a job's drive came to.
class Got:
	## Least clearance from the sidewalks and the streets' edge (negative: over), and where.
	var clear := Junctions.NEAR
	var clear_at := Vector2.ZERO
	## The fastest it went, px/s.
	var top_speed := 0.0
	## Its speeds through the arc summed, and the frames they were read on.
	var arc_speeds := 0.0
	var arc_ticks := 0
	## Its clearance on the first frame measured; how fast it went, and how near the body was to a
	## junction corner, when it first went over.
	var start_clear := -INF
	var over_speed := 0.0
	var over_gap := INF
	## It reached the end of its line, how far off the exit's heading it was there, and whether it
	## was wholly on the exit arm.
	var arrived := false
	var askew := 180.0
	var on_arm := false
	## The solid things its body was against.
	var touched := {}

	## Its mean speed through the arc, px/s (0: it never got there).
	func arc_speed() -> float:
		return arc_speeds / maxi(arc_ticks, 1)
