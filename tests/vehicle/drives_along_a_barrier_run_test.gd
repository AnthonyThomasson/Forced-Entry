extends GameTest
## Ticket #360 with #344's jersey barriers (`docs/checkpoints.md` CP10): the joints of a run of
## barriers are no edge to a vehicle's hull. An empty car and van at top speed, flush along a built
## run or drifting into it at 0.5, 1.5 and 3 degrees, end up as they do against one unbroken
## barrier of the run's length, and are heard to crash as often. A crash into a built run's side
## or far end is one crash, where it met it.
##
## And every row of a checkpoint's barriers from every side, with vehicles built after them as a
## match builds its parked ones: no vehicle gets through a row or a step into it, each ends out of
## it, on its wheels, drives away and goes as against one lone barrier in the row's place, which
## holds it as a row does.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Rows := preload("res://tests/_vehicle/barrier_rows_probe.gd")
const TOP := { &"car": 1280.0, &"van": 880.0 }
const AWAY := { &"car": Vector2(60, 830), &"van": Vector2(200, 830) }
## The road face of the barriers along the other side, own x, and the own y of the two ends of
## their run.
const FACE := -156.0
const RUN_NEAR := -12.0
const RUN_FAR := -200.0
## The run as one barrier, `[middle (own y, from the arms' line), length]`.
const UNBROKEN: Array = [[184.0, 188.0]]
## Each `[how far (px) the flank starts off the face, drift (deg) into it]`: flush and straight,
## then from 2 px off.
const DRIFTS := [[0.0, 0.0], [2.0, 0.5], [2.0, 1.5], [2.0, 3.0]]
## How far (px) the nose starts short of the run. Where it is at each physics step (21 px apart for
## a car at top speed) decides what of a joint it would meet, so several starts.
const STARTS := [12.0, 71.0, 85.0, 99.0, 130.0]
## The drive is read as the nose comes here (own y): past the run's far end, short of the arm's
## line and its motor post.
const READ_AT := -270.0
## How far the built run's outcome may be from the unbroken barrier's: sideways (px), heading
## (deg) and sideways speed (px/s).
const THROW := 4.0
const YAW := 2.0
const SPEED := 40.0
## A crash into the side of the run is aimed at the middle barrier (own y) at this slant (deg) and
## speed (px/s), one into its far end straight; each repeated from a kerb (px), which puts the hull
## over the barriers' feet.
const MIDDLE := -106.0
## Where (own x) a vehicle stands that comes at the run's far end.
const END_X := -136.0
const SLANT := 35.0
const CRASH_SPEED := 600.0
const KERB := 3.0
## Top speed, and a middle one, px/s.
const FAST := 1280.0
const MIDDLING := 500.0
## How long (physics frames) a way at a row is watched, and then how long a vehicle is given to
## settle once stopped, and to leave.
const WATCHED := 45
const SETTLE := 40
const LEAVE := 20
## How far (px) past a row's face a body may come at any step: a step at top speed (21 px) and what
## a car struck off its middle swings in before it is pushed out. And how far it may be left in the
## row once it has settled.
const STEP := 30.0
const SUNK := 3.0
## Where a copy's driver waits, own, clear of every vehicle's way.
const DRIVER := Vector2(-500.0, 700.0)


func describe() -> Dictionary:
	return {
		"name": "A run of barriers has no seams to a vehicle",
		"description": "A car and a van at top speed, flush along or drifting into a built run "
			+ "of jersey barriers, end up as against one unbroken barrier; a crash is one.",
		"tags": ["checkpoint", "vehicle", "barrier", "3d", "crash", "seam"],
		"timeout": 600.0,
	}


func configure(s: TestSetup) -> void:
	Rows.arena(s)
	for kind: StringName in TOP:
		s.vehicle(kind, kind, Maps.at(AWAY[kind].x, AWAY[kind].y), -PI * 0.5)
	for lane in Rows.LANES.size():
		var at := Rows.origin(lane) + DRIVER
		s.actor(StringName("driver%d" % lane), &"puppet", at)


func run(t: TestContext) -> void:
	var built_barriers := CheckpointHardwareConfig.city_barriers
	var checkpoint := await _spawn(t)
	var built := await _drives(t)
	checkpoint.queue_free()
	await t.frames(3)
	StaticLedger.override(CheckpointHardwareConfig, &"city_barriers", UNBROKEN)
	checkpoint = await _spawn(t)
	var unbroken := await _drives(t)
	t.check(
		checkpoint.get_node_or_null(^"city_barrier_1") == null,
		"premise: the second run is one barrier",
	)
	for what: String in built:
		var a: Dictionary = built[what]
		var b: Dictionary = unbroken[what]
		t.check(b["met"], "premise: %s meets the unbroken barrier" % what)
		t.check(
			a["crashes"] == b["crashes"],
			"%s: %d crashes, against one unbroken barrier %d" % [what, a["crashes"], b["crashes"]],
		)
		t.check(
			absf(a["thrown"] - b["thrown"]) <= THROW
				and absf(angle_difference(a["yaw"], b["yaw"])) <= deg_to_rad(YAW)
				and absf(a["aside"] - b["aside"]) <= SPEED,
			"%s: %s, against one unbroken barrier %s" % [what, _say(a), _say(b)],
		)
	checkpoint.queue_free()
	await t.frames(3)
	StaticLedger.override(CheckpointHardwareConfig, &"city_barriers", built_barriers)
	checkpoint = await _spawn(t)
	# the run alone: posts, a boom, a fence and a floodlight stand just past its far end
	for piece in checkpoint.get_children():
		if not piece.name.begins_with("city_barrier"):
			piece.queue_free()
	await t.frames(3)
	await _crashes(t)
	checkpoint.queue_free()
	await t.frames(3)
	await _every_side(t)


## The checkpoint without its unseen line: the drives are read past the run, short of the line.
func _spawn(t: TestContext) -> Checkpoint:
	var checkpoint := await Maps.spawn(t)
	checkpoint.line.queue_free()
	await t.frames(2)
	return checkpoint


## Every drift by both vehicles: `{ what: outcome }`.
func _drives(t: TestContext) -> Dictionary:
	var out := {}
	for kind: StringName in TOP:
		for start: float in STARTS:
			for drift: Array in DRIFTS:
				var what := "a %s from %.0f px short, %.0f px off, drifting %.1f deg" % [
					kind, start, drift[0], drift[1],
				]
				out[what] = await _drive(t, kind, start, drift)
		await _put(t, t.vehicle(kind) as Node2D, AWAY[kind], 0.0)
	return out


## The `kind`, its nose `start` px short of the run, set going at top speed along `way`, one of
## `DRIFTS`, and read as its nose comes to `READ_AT`: `{ thrown (px it ended from its own x), yaw
## (rad off straight), aside (px/s across the road), met (its flank reached the face), crashes }`.
func _drive(t: TestContext, kind: StringName, start: float, way: Array) -> Dictionary:
	var car := t.vehicle(kind) as Node2D
	var half: Vector2 = Street.OUTLINE[kind][0]
	var drift: float = way[1]
	var from := Vector2(FACE + half.y + float(way[0]), RUN_NEAR + start + half.x)
	await _put(t, car, from, -drift)
	var heading := Vector2(0, -1).rotated(-deg_to_rad(drift))
	var before := _crash_events(t).size()
	car.linear_velocity = Maps.dir(heading.x, heading.y) * float(TOP[kind])
	var least := INF
	var own := Transform2D.IDENTITY
	for i in 60:
		await t.frames(1)
		own = Maps.frame().affine_inverse() * car.global_transform
		var nose := INF
		for point in Street.outline(kind):
			least = minf(least, (own * point).x)
			nose = minf(nose, (own * point).y)
		if nose <= READ_AT:
			break
	var velocity := Maps.frame().affine_inverse().basis_xform(car.linear_velocity)
	return {
		"thrown": own.origin.x - from.x,
		"yaw": angle_difference(-PI * 0.5, own.get_rotation()),
		"aside": velocity.x,
		"met": least <= FACE + 0.5,
		"crashes": _crash_events(t).size() - before,
	}


func _say(outcome: Dictionary) -> String:
	return "%.1f px aside, %.1f deg, %.0f px/s across" % [
		outcome["thrown"], rad_to_deg(outcome["yaw"]), outcome["aside"],
	]


## A crash into the built run is one crash, where it met it: into the side at the middle barrier and
## into the far end, with the vehicle low, its hull over the barriers' feet or not, and from on a
## kerb, clear of them.
func _crashes(t: TestContext) -> void:
	var side := Vector2(0, -1).rotated(-deg_to_rad(SLANT))
	for kind: StringName in TOP:
		var half: Vector2 = Street.OUTLINE[kind][0]
		for raised: float in [0.0, KERB]:
			# the side: the leading corner 300 px short of the middle barrier's face
			await _crash(t, "a %s crashed into the side from %.0f px up" % [kind, raised], {
				"kind": kind, "raised": raised, "heading": side,
				"from": Vector2(FACE, MIDDLE) - _corner(kind, side) - side * 300.0,
				"met": Rect2(FACE - 4.0, MIDDLE - 28.0, 8.0, 56.0),
			})
			await _crash(t, "a %s crashed into the far end from %.0f px up" % [kind, raised], {
				"kind": kind, "raised": raised, "heading": Vector2(0, 1),
				"from": Vector2(END_X, RUN_FAR - 200.0 - half.x),
				"met": Rect2(FACE - 24.0, RUN_FAR - 4.0, 28.0, 8.0),
			})


## Where the outline of a `kind` heading along `way` reaches furthest that way, from its origin.
func _corner(kind: StringName, way: Vector2) -> Vector2:
	var best := Vector2.ZERO
	for point in Street.outline(kind):
		var offset := point.rotated(way.angle())
		if offset.dot(way) > best.dot(way):
			best = offset
	return best


## The `shot` `{ kind, raised, from, heading, met }`: the `kind`, standing at own point `from` and
## `raised` px up, driven along `heading` into the run; one crash is heard, inside `met` (own
## frame).
func _crash(t: TestContext, what: String, shot: Dictionary) -> void:
	var car := t.vehicle(shot["kind"]) as Node2D
	var raised: float = shot["raised"]
	var heading: Vector2 = shot["heading"]
	var met: Rect2 = shot["met"]
	var slab: Node = null
	if raised > 0.0:
		var under := Rect2(Maps.at(FACE - 150.0, -700.0), Vector2(506.0, 1300.0))
		slab = Street.raise(t, under, raised)
	await _put(t, car, shot["from"], rad_to_deg(angle_difference(-PI * 0.5, heading.angle())))
	car.set(&"sleeping", false)
	await t.frames(30)
	t.check(Street.height(car) > raised - 1.0, "premise: %s stands there" % what)
	var before := _crash_events(t).size()
	car.linear_velocity = Maps.dir(heading.x, heading.y) * CRASH_SPEED
	await t.until(func(): return _crash_events(t).size() > before, 2.0)
	await t.frames(6)
	var heard := _crash_events(t).slice(before)
	t.check(heard.size() == 1, "%s: one crash (%d)" % [what, heard.size()])
	if not heard.is_empty():
		var at := Maps.frame().affine_inverse() * (heard[0]["position"] as Vector2)
		t.check(met.has_point(at), "%s: where it met it (%v)" % [what, at])
	if slab != null:
		slab.queue_free()
	await _put(t, car, AWAY[shot["kind"]], 0.0)


func _crash_events(t: TestContext) -> Array:
	return t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash")


## Put `car` at rest at own point `at`, turned `slant` deg to the right of straight out.
func _put(t: TestContext, car: Node2D, at: Vector2, slant: float) -> void:
	car.linear_velocity = Vector2.ZERO
	car.angular_velocity = 0.0
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), -PI * 0.5 + deg_to_rad(slant))
	car.linear_velocity = Vector2.ZERO
	car.angular_velocity = 0.0


## Every row from every side, a car and a van at once, each at its own copy of the checkpoint and
## again at one whose rows are lone barriers.
func _every_side(t: TestContext) -> void:
	var checkpoints: Array[Checkpoint] = []
	for lane in Rows.LANES.size():
		checkpoints.append(Rows.spawn(t, lane))
	await t.frames(3)
	for row: String in Rows.ROWS:
		var covered := Rows.covered(checkpoints[0], row)
		var box: Rect2 = Rows.BOXES[row]
		t.check(covered.is_equal_approx(box), "premise: %s covers %s (%s)" % [row, box, covered])
	var cars: Array[Node2D] = []
	var elsewhere := _walled_elsewhere(t)
	for lane in Rows.LANES.size():
		var kind: StringName = Rows.LANES[lane][0]
		cars.append(Rows.vehicle(t, kind, Rows.origin(lane) + Vector2(0.0, 600.0)))
	await t.frames(3)
	for car in cars:
		var excepted := (TwinSpace.leader_of(car) as PhysicsBody3D).get_collision_exceptions()
		t.check(not excepted.is_empty(), "a vehicle built after the barriers is excepted from them")
		t.check(not excepted.has(elsewhere), "and from no walled twin of another space")
	for way: Array in _ways():
		await _try(t, cars, way[0], way[1])
	await _back_out(t, cars, "the city row", Rows.hit(Rows.CITY_ROAD, Vector2(-1, 0), 0.0, 0.0))
	await _back_out(
		t,
		cars,
		"the far sidewalk's row",
		Rows.hit(Rows.SIDE, Vector2(0, -1), 0.0, 0.0),
	)
	for checkpoint in checkpoints:
		Rows.strip(checkpoint)
	await t.frames(3)
	for way: Array in _open_ways():
		await _try(t, cars, way[0], way[1])
	await _back_out(t, cars, "the exit row", Rows.hit(Rows.EXIT_ROAD, Vector2(1, 0), 0.0, 0.0))


## A walled body in a twin space of its own, which no vehicle of this one has to do with.
func _walled_elsewhere(t: TestContext) -> PhysicsBody3D:
	var other := TwinSpace.new()
	t.world.add_child(other)
	var body := StaticBody3D.new()
	body.add_to_group(TwinSpace.WALLED)
	other.add_child(body)
	return body


## The ways with the whole checkpoint standing, `[what, way]`.
func _ways() -> Array:
	var out: Array = [
		["slow and flush along the city row", Rows.scrape(
			Rows.CITY_ROAD, Vector2(-156, 20), Vector2(0, -1), { "speed": 100.0 }
		)],
		["drifting 0.5 deg along the city row", Rows.scrape(
			Rows.CITY_ROAD, Vector2(-156, -40), Vector2(0, -1),
			{ "speed": FAST, "off": 2.0, "drift": 0.5 }
		)],
		["drifting 1.5 deg along the city row's back", Rows.scrape(
			Rows.CITY_BACK, Vector2(-176, 20), Vector2(0, -1),
			{ "speed": FAST, "off": 2.0, "drift": 1.5 }
		)],
		["30 deg into the city row's back", Rows.hit(
			Rows.CITY_BACK, Vector2(0.5, -0.87), 150.0, MIDDLING
		)],
		["drifting 1.5 deg along the far sidewalk's row", Rows.scrape(
			Rows.SIDE, Vector2(-450, -280), Vector2(-1, 0),
			{ "speed": FAST, "off": 2.0, "drift": 1.5 }
		)],
		["30 deg into the far sidewalk's row", Rows.hit(
			Rows.SIDE, Vector2(-0.87, -0.5), 150.0, MIDDLING
		)],
		["into the corner of the far sidewalk's row and the motor post", Rows.hit(
			{
				"at": Vector2(-195, -280), "out": Vector2(0, 1), "ends": [-900.0, -192.0],
				"box": "side_barrier",
			},
			Vector2(0.7, -0.7), 120.0, FAST
		)],
	]
	for slant: float in [10.0, 30.0, 60.0]:
		for speed: float in [MIDDLING, FAST]:
			var heading := Vector2(0, -1).rotated(-deg_to_rad(slant))
			out.append([
				"%.0f deg into the city row at %.0f px/s" % [slant, speed],
				Rows.hit(Rows.CITY_ROAD, heading, 150.0, speed),
			])
	return out


## The ways that need the rows alone: their ends, and the exit row, which an arm and the booth
## stand by.
func _open_ways() -> Array:
	return [
		["into the city row's near end", Rows.hit(Rows.CITY_NEAR, Vector2(0, -1), 200.0, FAST)],
		["into the city row's far end", Rows.hit(Rows.CITY_FAR, Vector2(0, 1), 150.0, FAST)],
		["into the exit row's near end", Rows.hit(Rows.EXIT_NEAR, Vector2(0, -1), 200.0, FAST)],
		["into the exit row's far end", Rows.hit(Rows.EXIT_FAR, Vector2(0, 1), 100.0, FAST)],
		["slow and flush along the exit row", Rows.scrape(
			Rows.EXIT_ROAD, Vector2(156, -340), Vector2(0, -1), { "speed": 100.0 }
		)],
		["drifting 1.5 deg along the exit row", Rows.scrape(
			Rows.EXIT_ROAD, Vector2(156, -340), Vector2(0, -1),
			{ "speed": FAST, "off": 2.0, "drift": 1.5 }
		)],
		["30 deg into the exit row's back", Rows.hit(
			Rows.EXIT_BACK, Vector2(-0.5, -0.87), 150.0, MIDDLING
		)],
	]


## The `cars`, each set on `way` at its copy: none gets through its row, each goes as its like at
## the lone barrier, ends on its wheels and leaves.
func _try(t: TestContext, cars: Array[Node2D], what: String, way: Dictionary) -> void:
	await _line_up(t, cars, way)
	for lane in cars.size():
		cars[lane].linear_velocity = (way["heading"] as Vector2) * float(way["speed"])
	var held := [true, true, true, true]
	var met := [false, false, false, false]
	var deepest := [0.0, 0.0, 0.0, 0.0]
	for i in WATCHED:
		await t.frames(1)
		for lane in cars.size():
			var copy := Rows.origin(lane)
			var at := cars[lane].global_position - copy
			held[lane] = held[lane] and not Rows.through(at, way["face"])
			met[lane] = (met[lane]
					or Rows.at_row(cars[lane], Rows.LANES[lane][0], copy, way["face"]))
			deepest[lane] = maxf(
				deepest[lane], Rows.past(cars[lane], Rows.LANES[lane][0], copy, way["face"])
			)
	var ends: Array = []
	for lane in cars.size():
		ends.append(cars[lane].global_position - Rows.origin(lane))
		t.check(met[lane], "%s, %s: reaches the row" % [_who(lane), what])
		t.check(held[lane], "%s, %s: held by the row" % [_who(lane), what])
		t.check(
			deepest[lane] <= STEP,
			"%s, %s: never a step into the row (%.1f px)" % [_who(lane), what, deepest[lane]],
		)
		cars[lane].linear_velocity = Vector2.ZERO
		cars[lane].angular_velocity = 0.0
	for lane in 2:
		var built: Vector2 = ends[lane]
		var lone: Vector2 = ends[lane + 2]
		t.check(
			built.distance_to(lone) <= THROW,
			"%s, %s: ends at %v, against the lone barrier %v" % [_who(lane), what, built, lone],
		)
	await _leaves(t, cars, what, way)


## Each of `cars`, once settled, is out of the row of `way`, on its wheels, and moves off back
## against `way`.
func _leaves(t: TestContext, cars: Array[Node2D], what: String, way: Dictionary) -> void:
	await t.frames(SETTLE)
	var away: Vector2 = -(way["heading"] as Vector2)
	var from: Array = []
	for lane in cars.size():
		var left := Rows.sunk(cars[lane], Rows.LANES[lane][0], Rows.origin(lane), way["face"])
		t.check(left <= SUNK, "%s, %s: ends out of the row (%.1f px in)" % [_who(lane), what, left])
		t.check(Rows.on_its_wheels(cars[lane]), "%s, %s: on its wheels" % [_who(lane), what])
		from.append(cars[lane].global_position)
		cars[lane].linear_velocity = away * 150.0
	await t.frames(LEAVE)
	for lane in cars.size():
		var moved: float = cars[lane].global_position.distance_to(from[lane])
		t.check(moved > 20.0, "%s, %s: drives away (%.0f px)" % [_who(lane), what, moved])


## Each of `cars` stood with its nose on the row, as `way` points it, is backed out by a driver.
func _back_out(t: TestContext, cars: Array[Node2D], what: String, way: Dictionary) -> void:
	await _line_up(t, cars, way)
	var drivers: Array[StringName] = []
	for lane in cars.size():
		drivers.append(StringName("driver%d" % lane))
		var seated := await VehicleRide.board_by(t, drivers[lane], cars[lane], &"front_left")
		if not t.require(seated, "%s takes the wheel at %s" % [_who(lane), what]):
			return
	var from: Array = []
	for lane in cars.size():
		from.append(cars[lane].global_position)
		t.puppet(drivers[lane]).drive(-1.0, 0.0, false)
	await t.seconds(1.0)
	for lane in cars.size():
		t.puppet(drivers[lane]).drive(0.0, 0.0, true)
		var back: float = (from[lane] - cars[lane].global_position).dot(way["heading"])
		t.check(back > 40.0, "%s backs out of %s (%.0f px)" % [_who(lane), what, back])
	await t.seconds(2.0)
	for lane in cars.size():
		t.check(Rows.on_its_wheels(cars[lane]), "%s, out of %s: on its wheels" % [_who(lane), what])
		t.puppet(drivers[lane]).drive(0.0, 0.0, false)
		t.check(await VehicleRide.exit(t, drivers[lane]), "%s's driver gets out" % _who(lane))
		await VehicleRide.place(t, drivers[lane], Rows.origin(lane) + DRIVER)


## Each of `cars` at rest where `way` starts it at its copy, facing along it.
func _line_up(t: TestContext, cars: Array[Node2D], way: Dictionary) -> void:
	var heading: Vector2 = way["heading"]
	for lane in cars.size():
		var car := cars[lane]
		car.linear_velocity = Vector2.ZERO
		car.angular_velocity = 0.0
		car.global_position = Rows.origin(lane) + Rows.start(Rows.LANES[lane][0], way)
		car.global_rotation = heading.angle()
	await t.frames(TwinSpace.PARK_SPREAD + 2)


func _who(lane: int) -> String:
	return "a %s at %s" % [
		Rows.LANES[lane][0], "lone barriers" if Rows.LANES[lane][1] else "the built rows",
	]
