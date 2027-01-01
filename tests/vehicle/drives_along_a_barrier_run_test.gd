extends GameTest
## Ticket #360 with #344's jersey barriers (`docs/checkpoints.md` CP10): the joints of a run of
## barriers are no edge to a vehicle's hull. An empty car and van at top speed, flush along a built
## run or drifting into it at 0.5, 1.5 and 3 degrees, end up as they do against one unbroken
## barrier of the run's length, and are heard to crash as often. A crash into a built run's side
## or far end is one crash, where it met it.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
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
## a car at top speed) decides what of a joint it would meet, so two starts.
const STARTS := [12.0, 130.0]
## The drive is read as the nose comes here (own y): past the run's far end, short of the arm's
## line and its motor post.
const READ_AT := -270.0
## How far the built run's outcome may be from the unbroken barrier's: sideways (px, plus a share
## of that one's throw: a hit on the run's end at top speed lands a few px apart), heading (deg) and
## sideways speed (px/s).
const THROW := 4.0
const SHARE := 0.08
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


func describe() -> Dictionary:
	return {
		"name": "A run of barriers has no seams to a vehicle",
		"description": "A car and a van at top speed, flush along or drifting into a built run "
			+ "of jersey barriers, end up as against one unbroken barrier; a crash is one.",
		"tags": ["checkpoint", "vehicle", "barrier", "3d", "crash", "seam"],
		"timeout": 200.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	for kind: StringName in TOP:
		s.vehicle(kind, kind, Maps.at(AWAY[kind].x, AWAY[kind].y), -PI * 0.5)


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
			absf(a["thrown"] - b["thrown"]) <= THROW + SHARE * absf(b["thrown"])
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
		"met": least <= FACE + 1.5,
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
