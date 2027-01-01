extends GameTest
## Ticket #360 with #344's unseen line (`docs/checkpoints.md` CP18), on built checkpoints with their
## own kerbs and hardware: a car and a van at top speed that come at the line over the sidewalks, up
## the road's edges, along the walls or slantwise past the barriers, empty or with a fighter at the
## wheel, never get through it; a civilian's, with its wheels up on the sidewalk, does.

const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const TOP := { &"car": 1280.0, &"van": 880.0 }
const FIGHTERS := { &"car": &"invader", &"van": &"defender" }
## Half the line's depth, and how deep a vehicle at rest against it may sit in it (px).
const HALF_LINE := 16.0
const TOUCH := 6.0
## How far from the middle a vehicle's centre starts, out on the outer street (own y), straight at
## the line; and how far back along its heading a slanting one starts from the line.
const START_Y := 130.0
const SLANT_RUN := 340.0
const SLANTS: Array[float] = [35.0, 62.0]
## The least (px) a run starts a nose short of the line's near face, over a frame's travel at top
## speed: a start nearer than that is no run at it.
const RUN_IN := 25.0
## The strip of sidewalk (px) between the driving lanes and the barriers along the road's edge: a
## vehicle running along their face has its wheels up on it.
const BARRIER_STRIP := 6.0
## How far (px) short of the line's near face a nose counts as come to it.
const AT := 20.0
## The approaches that never come to the line, each `"<place> <kind> <way>"` with the start of the
## name of what stops it, or of what stands where its run would start when no run has room to.
const BLOCKED := {
	"1 car by the left wall": "city_barrier", "1 car on the left edge": "city_barrier",
	"1 car by the right wall": "Sign",
	"1 van by the left wall": "city_barrier", "1 van on the left edge": "city_barrier",
	"1 van on the right edge": "Sign", "1 van by the right wall": "Sign",
	"1 van slantwise 35 to the right": "Sign",
	"4 car by the left wall": "city_barrier", "4 car on the left edge": "city_barrier",
	"4 car by the right wall": "Walls",
	"4 van by the left wall": "city_barrier", "4 van on the left edge": "city_barrier",
	"4 van by the right wall": "Walls",
	"6 car by the left wall": "Walls", "6 car on the left edge": "city_barrier",
	"6 car by the right wall": "Walls", "6 car slantwise 35 to the left": "city_barrier",
	"6 van by the left wall": "Walls", "6 van on the left edge": "city_barrier",
	"6 van by the right wall": "Walls", "6 van slantwise 35 to the left": "city_barrier",
}


func describe() -> Dictionary:
	return {
		"name": "The unseen line stops vehicles that come over the sidewalks",
		"description": "At three built checkpoints a car and a van, empty and a fighter's, at top "
			+ "speed over both sidewalks, the road's edges and slantwise, never get through the "
			+ "line; a civilian's with wheels on the sidewalk does.",
		"tags": ["checkpoint", "vehicle", "line", "district", "kerb", "barrier"],
		"timeout": 400.0,
	}


func configure(s: TestSetup) -> void:
	Ways.declare(s, true)
	s.actor(&"invader", &"puppet", Ways.PARKED + Vector2(300, 400), { "faction": Factions.INVADER })
	s.actor(&"defender", &"puppet", Ways.PARKED + Vector2(300, 600), {
		"faction": Factions.HOUSEHOLD,
	})


func run(t: TestContext) -> void:
	var district := await Ways.generate(t)
	var built := Ways.standing(district)
	if not t.require(built.size() == 3, "three checkpoints (%d)" % built.size()):
		return
	await _all(t, built, "empty")
	for kind: StringName in FIGHTERS:
		var car := t.vehicle(kind) as Node2D
		await _park(t, kind)
		if not t.require(
				await VehicleRide.board_by(t, FIGHTERS[kind], car, &"front_left"),
				"the %s's fighter gets in" % kind,
		):
			return
	await _all(t, built, "a fighter's")
	for kind: StringName in FIGHTERS:
		await _park(t, kind)
		t.check(await VehicleRide.exit(t, FIGHTERS[kind]), "the %s's fighter gets out" % kind)
		await VehicleRide.place(t, FIGHTERS[kind], Ways.PARKED + Vector2(600, 400))
	if not await Ways.board(t):
		return
	for checkpoint: Checkpoint in built:
		for kind: StringName in TOP:
			await _civilian(t, checkpoint, kind)


## Every approach to every checkpoint of `built` by both vehicles, `who` naming who is aboard: each
## comes to the line unless `BLOCKED` says what stands in its way, and between them they come to it
## with a wheel on each sidewalk, at every checkpoint and by each kind.
func _all(t: TestContext, built: Array, who: String) -> void:
	# `[place, kind, sidewalk]` of each that was at the line with a wheel on that sidewalk
	var reached := {}
	for checkpoint: Checkpoint in built:
		var place: int = checkpoint.record["place"]
		for kind: StringName in TOP:
			for way: Array in _ways(checkpoint, kind):
				var what := "place %d, %s %s %s" % [place, who, kind, way[0]]
				var seen := await _charge(t, checkpoint, kind, way, what)
				_judge(t, seen, "%d %s %s" % [place, kind, way[0]], what)
				if seen["pavement"] and way[3] != 0.0:
					reached[[place, kind, way[3]]] = true
	_covered(t, built, reached, who)


## The approach seen as `seen` came to the line, unless `BLOCKED` lists its `key` with what stopped
## it.
func _judge(t: TestContext, seen: Dictionary, key: String, what: String) -> void:
	var by: String = BLOCKED.get(key, "")
	if by == "":
		t.check(seen["at_line"], "%s comes to the line" % what)
		return
	var stopped: bool = seen["touching"].any(func(n): return n.begins_with(by))
	t.check(
		stopped and not seen["at_line"],
		"%s is stopped short by %s (%s)" % [what, by, seen["touching"]],
	)


## The approaches did come to the line over both sidewalks: at every checkpoint, and by each kind.
func _covered(t: TestContext, built: Array, reached: Dictionary, who: String) -> void:
	for side: float in [-1.0, 1.0]:
		var walk := "booth's" if side == signf(built[0].record["side"]) else "other"
		for checkpoint: Checkpoint in built:
			var place: int = checkpoint.record["place"]
			t.check(
				TOP.keys().any(func(kind): return reached.has([place, kind, side])),
				"place %d: %s vehicle reaches the line on the %s sidewalk" % [place, who, walk],
			)
		for kind: StringName in TOP:
			t.check(
				built.any(func(c): return reached.has([c.record["place"], kind, side])),
				"%s %s reaches the line on the %s sidewalk" % [who, kind, walk],
			)


## The ways at the line, each `[name, point (own), heading (own direction), the sidewalk it is on
## (own sign of x; 0: none), run]`, starting `run` px short of the point: straight along both walls,
## both road edges and the middle, and slantwise at both corners, shallow and steep.
func _ways(checkpoint: Checkpoint, kind: StringName) -> Array:
	var record := checkpoint.record
	var half: float = record["half"]
	var wide: float = (Street.OUTLINE[kind][0] as Vector2).y
	var left: float = record["left"]
	var right: float = record["right"]
	var ahead := Vector2(0, -1)
	var out: Array = []
	for row: Array in [["by the left wall", left + wide + 4.0, -1.0], ["on the left edge", -half,
			-1.0], ["along the left barriers", -half - BARRIER_STRIP + wide, -1.0],
			["down the middle", 0.0, 0.0], ["on the right edge", half, 1.0],
			["by the right wall", right - wide - 4.0, 1.0]]:
		out.append([row[0], Vector2(row[1], START_Y), ahead, row[2], 0.0])
	var face: float = float(record["line_y"]) + HALF_LINE
	for slant in SLANTS:
		for row: Array in [["left", left + 60.0, -1.0], ["right", right - 60.0, 1.0]]:
			var heading := ahead.rotated(float(row[2]) * deg_to_rad(slant))
			var name := "slantwise %.0f to the %s" % [slant, row[0]]
			out.append([name, Vector2(row[1], face), heading, row[2], SLANT_RUN])
	return out


## Send the `kind` along `way` at top speed and watch it: `{ at_line, pavement (a wheel stood on
## one as it came to the line), touching (the names of what its hull was against at its
## furthest) }`. A way with no clear start is not driven: `touching` is then what stands where its
## whole run would start it.
func _charge(
	t: TestContext,
	checkpoint: Checkpoint,
	kind: StringName,
	way: Array,
	what: String,
) -> Dictionary:
	var car := t.vehicle(kind) as Node2D
	# the other vehicle out of the way: it would be left against the line from its own run
	await _park(t, &"van" if kind == &"car" else &"car")
	var frame: Transform2D = checkpoint.record["frame"]
	var start: Variant = _start(t, car, kind, checkpoint, way)
	if start == null:
		var there := _against(t, car, 0.0, _pose(frame, way, way[4]))
		return { "at_line": false, "pavement": false, "touching": there }
	var pose: Transform2D = start
	await VehicleRide.move_vehicle(t, car, pose.origin, pose.get_rotation())
	var inside := _against(t, car, 0.0, car.global_transform)
	t.check(inside.is_empty(), "premise: %s starts clear of everything %s" % [what, inside])
	car.linear_velocity = pose.x * float(TOP[kind])
	var driven := car.driver() != null
	if driven:
		t.puppet(FIGHTERS[kind]).drive(1.0, 0.0, false)
	var seen := await _watch(t, checkpoint, car, kind)
	if driven:
		t.puppet(FIGHTERS[kind]).drive(0.0, 0.0, false)
	var line: float = checkpoint.record["line_y"]
	var end := _far_point(checkpoint, car, kind)
	t.check(seen["nose"] >= line - HALF_LINE, "%s never gets through (%.1f)" % [what, seen["nose"]])
	t.check(end >= line + HALF_LINE - TOUCH, "%s ends this side of it (%.1f)" % [what, end])
	car.linear_velocity = Vector2.ZERO
	seen["at_line"] = seen["nose"] <= line + HALF_LINE + AT
	return seen


## Watch the `car` run for the line:
## `{ nose (its furthest point's least own y), pavement, touching }`.
func _watch(
	t: TestContext,
	checkpoint: Checkpoint,
	car: Node2D,
	kind: StringName,
) -> Dictionary:
	var near: float = float(checkpoint.record["line_y"]) + HALF_LINE + AT
	var seen := { "nose": INF, "pavement": false, "touching": [] }
	for i in 60:
		await t.frames(1)
		var far := _far_point(checkpoint, car, kind)
		if far <= near and seen["nose"] > near:
			seen["pavement"] = Bumps.felt(car).any(func(f): return f > -0.5 and f < 0.5)
		if far <= seen["nose"] + 0.5:
			_note(seen, far, _against(t, car, 3.0, car.global_transform))
	return seen


## Take the nose at `far`, its furthest yet or as far, into `seen`, with what it is `against`.
func _note(seen: Dictionary, far: float, against: Array) -> void:
	if far < seen["nose"] - 0.5:
		seen["touching"] = []
	seen["nose"] = minf(seen["nose"], far)
	for called: String in against:
		if not seen["touching"].has(called):
			seen["touching"].append(called)


## The plan pose `back` px short of the point of `way`, heading as it goes.
func _pose(frame: Transform2D, way: Array, back: float) -> Transform2D:
	var heading := frame.basis_xform(way[2]).angle()
	return Transform2D(heading, frame * (way[1] - (way[2] as Vector2) * back))


## Where `way` starts the `car`, a `kind` (a plan pose): its whole run short of its point, or as
## much of it as leaves the start clear of everything solid and the nose `RUN_IN` short of the
## line; null when none does.
func _start(
	t: TestContext,
	car: Node2D,
	kind: StringName,
	checkpoint: Checkpoint,
	way: Array,
) -> Variant:
	var frame: Transform2D = checkpoint.record["frame"]
	var face: float = float(checkpoint.record["line_y"]) + HALF_LINE
	var back: float = way[4]
	while true:
		var at := _pose(frame, way, back)
		var own := frame.affine_inverse() * at
		var short := Array(Street.outline(kind)).all(
			func(p: Vector2) -> bool: return (own * p).y >= face + RUN_IN
		)
		if short and _against(t, car, 0.0, at).is_empty():
			return at
		if back <= 0.0:
			break
		back = maxf(back - 20.0, 0.0)
	return null


## The names of what stands within `margin` px of the `car`'s hull, were the car at plan pose `at`.
func _against(t: TestContext, car: Node2D, margin: float, at: Transform2D) -> Array:
	var body := TwinSpace.leader_of(car) as VehicleBody
	var hull := body.get_child(0) as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull.shape
	# as it would stand on the floor there, whatever height it stands at now
	query.transform = PlanSpace.lift_transform(at) * hull.transform
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = margin * RenderConfig.unit
	var out: Array = []
	for hit: Dictionary in t.world.twin_space().space().intersect_shape(query, 16):
		var owner := TwinSpace.owner_of(hit["collider"])
		if owner == car:
			continue
		var called := String(owner.name if owner != null else hit["collider"].name)
		if not out.has(called):
			out.append(called)
	return out


## A civilian's `kind` drives out with its booth-side wheels up on the sidewalk, as far as the
## arm's motor post, past the line.
func _civilian(t: TestContext, checkpoint: Checkpoint, kind: StringName) -> void:
	var record := checkpoint.record
	var frame: Transform2D = record["frame"]
	# its booth-side flank 27 px out past the lanes
	var x: float = float(record["side"]) * (float(record["half"]) + 27.0
			- (Street.OUTLINE[kind][0] as Vector2).y)
	var car := t.vehicle(kind) as Node2D
	var heading := frame.basis_xform(Vector2(0, -1)).angle()
	await VehicleRide.move_vehicle(t, car, frame * Vector2(x, START_Y), heading)
	var puppet := t.puppet(Ways.DRIVERS[kind])
	puppet.drive(0.6, 0.0, false)
	var pavement := [false]
	var line: float = record["line_y"]
	var past := await t.until(
		func():
			pavement[0] = pavement[0] or Bumps.felt(car).any(func(f): return f > -0.5)
			return _far_point(checkpoint, car, kind) < line - 4.0,
		6.0,
	)
	puppet.drive(0.0, 0.0, false)
	var what := "place %d: a civilian's %s" % [record["place"], kind]
	t.check(past, "%s passes the line (%.1f)" % [what, _far_point(checkpoint, car, kind)])
	t.check(pavement[0], "%s has a wheel on the sidewalk" % what)
	car.linear_velocity = Vector2.ZERO
	await _park(t, kind)


## Put the `kind` back away from every checkpoint, at rest.
func _park(t: TestContext, kind: StringName) -> void:
	var at := Ways.PARKED + (Vector2.ZERO if kind == &"car" else Vector2(0, -500))
	var car := t.vehicle(kind) as Node2D
	car.linear_velocity = Vector2.ZERO
	await VehicleRide.move_vehicle(t, car, at, 0.0)


## The own y of the point of `car`'s outline furthest out of the district (the least).
func _far_point(checkpoint: Checkpoint, car: Node2D, kind: StringName) -> float:
	var frame: Transform2D = checkpoint.record["frame"]
	var own := frame.affine_inverse() * car.global_transform
	var least := INF
	for point in Street.outline(kind):
		least = minf(least, (own * point).y)
	return least
