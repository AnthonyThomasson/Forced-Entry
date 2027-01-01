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
## The strip of sidewalk (px) between the driving lanes and the barriers along the road's edge: a
## vehicle running along their face has its wheels up on it.
const BARRIER_STRIP := 6.0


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
	var reached := {}
	await _all(t, built, "empty", reached)
	for kind: StringName in FIGHTERS:
		var car := t.vehicle(kind) as Node2D
		await _park(t, kind)
		if not t.require(
				await VehicleRide.board_by(t, FIGHTERS[kind], car, &"front_left"),
				"the %s's fighter gets in" % kind,
		):
			return
	await _all(t, built, "a fighter's", reached)
	_covered(t, built, reached)
	for kind: StringName in FIGHTERS:
		await _park(t, kind)
		t.check(await VehicleRide.exit(t, FIGHTERS[kind]), "the %s's fighter gets out" % kind)
		await VehicleRide.place(t, FIGHTERS[kind], Ways.PARKED + Vector2(600, 400))
	if not await Ways.board(t):
		return
	for checkpoint: Checkpoint in built:
		for kind: StringName in TOP:
			await _civilian(t, checkpoint, kind)


## Every approach to every checkpoint of `built` by both vehicles, `who` naming who is aboard.
## `reached` takes `[place, kind, sidewalk]` for each that ended up at the line with a wheel on one.
func _all(t: TestContext, built: Array, who: String, reached: Dictionary) -> void:
	for checkpoint: Checkpoint in built:
		var place: int = checkpoint.record["place"]
		for kind: StringName in TOP:
			for way: Array in _ways(checkpoint, kind):
				var what := "place %d, %s %s %s" % [place, who, kind, way[0]]
				var seen := await _charge(t, checkpoint, kind, way, what)
				if seen["at_line"] and seen["pavement"] and way[3] != 0.0:
					reached[[place, kind, way[3]]] = true


## The approaches did come to the line over both sidewalks: at every checkpoint, and by each kind.
func _covered(t: TestContext, built: Array, reached: Dictionary) -> void:
	for side: float in [-1.0, 1.0]:
		var walk := "booth's" if side == signf(built[0].record["side"]) else "other"
		for checkpoint: Checkpoint in built:
			var place: int = checkpoint.record["place"]
			t.check(
				TOP.keys().any(func(kind): return reached.has([place, kind, side])),
				"place %d: a vehicle reaches the line on the %s sidewalk" % [place, walk],
			)
		for kind: StringName in TOP:
			t.check(
				built.any(func(c): return reached.has([c.record["place"], kind, side])),
				"a %s reaches the line on the %s sidewalk" % [kind, walk],
			)


## The ways at the line, each `[name, start (own), heading (own direction), the sidewalk it is on
## (own sign of x; 0: none)]`: straight along both walls, both road edges and the middle, and
## slantwise at both corners, shallow and steep.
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
		out.append([row[0], Vector2(row[1], START_Y), ahead, row[2]])
	var face: float = float(record["line_y"]) + HALF_LINE
	for slant in SLANTS:
		for row: Array in [["left", left + 60.0, -1.0], ["right", right - 60.0, 1.0]]:
			var heading := ahead.rotated(float(row[2]) * deg_to_rad(slant))
			var start := Vector2(row[1], face) - heading * SLANT_RUN
			out.append(["slantwise %.0f to the %s" % [slant, row[0]], start, heading, row[2]])
	return out


## Send the `kind` along `way` at top speed and watch it: `{ at_line, pavement (a wheel stood on
## one) }`.
func _charge(
	t: TestContext,
	checkpoint: Checkpoint,
	kind: StringName,
	way: Array,
	what: String,
) -> Dictionary:
	var record := checkpoint.record
	var frame: Transform2D = record["frame"]
	var car := t.vehicle(kind) as Node2D
	var heading: Vector2 = frame.basis_xform(way[2])
	# the other vehicle out of the way: it would be left against the line from its own run
	await _park(t, &"van" if kind == &"car" else &"car")
	await VehicleRide.move_vehicle(t, car, frame * (way[1] as Vector2), heading.angle())
	car.linear_velocity = heading * float(TOP[kind])
	var driven := car.driver() != null
	if driven:
		t.puppet(FIGHTERS[kind]).drive(1.0, 0.0, false)
	var nose := INF
	var pavement := false
	var high := 0.0
	for i in 60:
		await t.frames(1)
		nose = minf(nose, _far_point(checkpoint, car, kind))
		high = maxf(high, Street.height(car))
		pavement = pavement or Bumps.felt(car).any(func(f): return f > -0.5 and f < 0.5)
	if driven:
		t.puppet(FIGHTERS[kind]).drive(0.0, 0.0, false)
	var end := _far_point(checkpoint, car, kind)
	var line: float = record["line_y"]
	t.check(nose >= line - HALF_LINE, "%s never gets through the line (%.1f)" % [what, nose])
	t.check(end >= line + HALF_LINE - TOUCH, "%s ends this side of it (%.1f)" % [what, end])
	car.linear_velocity = Vector2.ZERO
	return { "at_line": nose <= line + HALF_LINE + 20.0, "pavement": pavement }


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
