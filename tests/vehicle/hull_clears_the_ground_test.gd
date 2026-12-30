extends GameTest
## V10 (#360): a vehicle's 3D hull never meets a floor or a kerb: its underside lies 5 px up between
## the axles and rises to the drawn sill (car 9, van 11) at the nose and tail, and it stays out of
## the floors through hard braking into a kerb and a fast crossing of it. A grenade on the floor
## still strikes it rather than rolling under anywhere round it: at the nose, the tail, along the
## flanks past the axles, parked on the floor and straddling a kerb. A line low along the floor is
## stopped at the body's face as if the hull reached the ground, though nothing that walks or drives
## meets anything there.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const TwinProbe := preload("res://tests/_general/twin_probe.gd")
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 800)
const KERB_AT := 900.0
## The spec's underside: its clearance between the axles, each kind's sill at nose and tail.
const CLEARANCE := 5.0
const SILL := { &"car": 9.0, &"van": 11.0 }
## The hulls at rest to be probed: kind -> where it stands.
const SHAPED := { &"car": Vector2(600, 400), &"van": Vector2(600, 800) }
## Each kind's brakes (px/s²).
const BRAKES := { &"car": 850.0, &"van": 480.0 }
## Braked lanes: kind, floor before the kerb, floor after, pace, whether the driver brakes.
const LANES := [
	[&"car", Street.ROAD, Street.PAVEMENT, 500.0, true],
	[&"car", Street.PAVEMENT, Street.ROAD, 500.0, true],
	[&"van", Street.ROAD, Street.PAVEMENT, 500.0, true],
	[&"van", Street.PAVEMENT, Street.ROAD, 500.0, true],
	[&"car", Street.ROAD, Street.PAVEMENT, 100.0, true],
	[&"car", Street.ROAD, Street.PAVEMENT, 1280.0, false],
	[&"van", Street.PAVEMENT, Street.ROAD, 880.0, false],
]
## Parked straddling a kerb for the grenades: kind, and which part is on the pavement (its nose:
## pitched; its left side: rolled).
const STRADDLING := [[&"car", "nose"], [&"van", "nose"], [&"car", "side"], [&"van", "side"]]
## The grenade's radius (px) and the speed it is rolled at (px/s).
const GRENADE := 3.0
const ROLL := 300.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle's hull clears the ground and stops a grenade",
		"description": "The underside of a car's and a van's 3D body is off the floor, rising to "
			+ "the sill at the ends; braking hard into a kerb it meets no floor; a grenade rolled "
			+ "at it is stopped.",
		"tags": ["vehicle", "car", "van", "3d", "hull", "suspension", "grenade", "kerb"],
		"timeout": 45.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 2400), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for kind: StringName in SHAPED:
		s.vehicle(kind, kind, SHAPED[kind])
	for i in LANES.size():
		s.vehicle(_id(i), LANES[i][0], Vector2(1400 + 400 * (i % 4), 500 + 600 * int(i / 4.0)))
		if LANES[i][4]:
			s.actor(_driver(i), &"puppet", Vector2(2800, 1500 + 150 * i))
	for i in STRADDLING.size():
		s.vehicle(_straddler(i), STRADDLING[i][0], Vector2(300 + 700 * i, 2100))


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	for kind: StringName in SHAPED:
		if not Probe.ready(t, kind):
			return
		_probe_underside(t, kind)
		_probe_lines(t, t.vehicle(kind) as Node2D)
	await _roll_grenades(t, SHAPED.keys(), "parked")
	_lay_street(t)
	await t.frames(3)
	await _straddle(t)
	await _roll_grenades(t, range(STRADDLING.size()).map(_straddler), "across a kerb")
	if not await _place(t):
		return
	await _brake_into_kerbs(t)


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _straddler(i: int) -> StringName:
	return StringName("k%d" % i)


func _driver(i: int) -> StringName:
	return StringName("d%d" % i)


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % 2, int(i / 2.0))


## How high (px over its body's ground level) the underside of `vehicle` is at `along` px ahead of
## its middle: a ray cast up from below at the middle of its width.
func _underside(t: TestContext, vehicle: Node2D, along: float) -> float:
	var at := vehicle.global_position + Vector2(along, 0)
	var base := Street.height(vehicle)
	var hit := TwinProbe.ray(
		t,
		PlanSpace.lift(at, base - 20.0),
		PlanSpace.lift(at, base + 100.0),
		PhysicsLayers.TWIN_VEHICLE,
	)
	return PlanSpace.height_of(hit["position"]) - base if not hit.is_empty() else INF


func _probe_underside(t: TestContext, kind: StringName) -> void:
	var vehicle := t.vehicle(kind) as Node2D
	var half: float = Street.OUTLINE[kind][0].x
	var axles: Vector2 = Street.AXLES[kind]
	var sill: float = SILL[kind]
	var wanted := {
		0.0: CLEARANCE, axles.x: CLEARANCE, axles.y: CLEARANCE,
		(axles.x + half) * 0.5: (CLEARANCE + sill) * 0.5,
		(axles.y - half) * 0.5: (CLEARANCE + sill) * 0.5,
		half - 0.5: sill, -half + 0.5: sill,
	}
	for along: float in wanted:
		t.expect_near(
			_underside(t, vehicle, along),
			wanted[along],
			0.3,
			"the %s's underside %.0f px ahead of its middle" % [kind, along],
		)


## A line along the floor, low under the raised ends, is stopped at the body's face; what walks and
## drives meets nothing there.
func _probe_lines(t: TestContext, vehicle: Node2D) -> void:
	for height: float in [1.0, 4.0, 8.0]:
		for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]:
			_probe_line(t, vehicle, way, height)
	var kind: StringName = vehicle.get("kind")
	var half: Vector2 = Street.OUTLINE[kind][0]
	for along: float in [-half.x + 2.0, half.x - 2.0]:
		t.check(not _walked_into(t, vehicle, along),
			"nothing that walks or drives meets the %s under its end at %.0f px" % [kind, along])


func _probe_line(t: TestContext, vehicle: Node2D, way: Vector2, height: float) -> void:
	var kind: StringName = vehicle.get("kind")
	var at := vehicle.global_position
	var up := Street.height(vehicle) + height
	var face := at + way * (Street.OUTLINE[kind][0] as Vector2)
	var hit := TwinProbe.ray(
		t, PlanSpace.lift(face + way * 40.0, up), PlanSpace.lift(at, up), PhysicsLayers.TWIN_ALL
	)
	var off := INF
	if not hit.is_empty():
		off = PlanSpace.plan_of(hit["position"]).distance_to(face)
	t.check(off < 0.5, "a line %.0f px up toward %s is stopped at the %s's face (%.1f px in)"
		% [height, way, kind, off])


## Whether what walks and drives meets the vehicle 3 px up, `along` px ahead of its middle.
func _walked_into(t: TestContext, vehicle: Node2D, along: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.0 * RenderConfig.unit
	query.shape = ball
	query.collision_mask = PhysicsLayers.TWIN_BLOCKS
	query.transform = Transform3D(Basis(), PlanSpace.lift(
		vehicle.global_position + Vector2(along, 0), Street.height(vehicle) + 3.0))
	var met: Array = t.world.twin_space().space().intersect_shape(query, 8)
	return met.any(func(found: Dictionary) -> bool:
		return TwinSpace.owner_of(found["collider"]) == vehicle)


## Rolled along the floor at every side of each vehicle of `ids`, a grenade never gets inside its
## outline: head-on at the nose and the tail, and at the flank between the axles, ahead of the front
## one and behind the rear one.
func _roll_grenades(t: TestContext, ids: Array, how: String) -> void:
	var throws: Array = []
	for id in ids:
		throws.append_array(_throws_at(t.vehicle(id) as Node2D))
	var flights: Array = []
	var deepest: Array[float] = []
	for throw: Array in throws:
		flights.append(_rolled(t, throw))
		deepest.append(INF)
	for _frame in 45:
		for i in throws.size():
			flights[i].step(t.world.twin_space().space(), 1.0 / 60.0)
			var apart: Vector2 = flights[i].at - (throws[i][0] as Node2D).global_position
			deepest[i] = minf(deepest[i], -apart.dot(throws[i][3]))
		await t.frames(1)
	for i in throws.size():
		var v: Node2D = throws[i][0]
		t.check(
			deepest[i] >= throws[i][4],
			"a grenade on the floor strikes the %s %s (%s) at the %s (%.1f px from its middle)"
				% [v.get("kind"), how, v.name, throws[i][1], deepest[i]],
		)


## The throws at vehicle `v`, each `[v, where, from (in its frame), which way, the distance from its
## middle the grenade must not come within]`.
func _throws_at(v: Node2D) -> Array:
	var half: Vector2 = Street.OUTLINE[v.get("kind")][0]
	var past: float = half.x - Street.OUTLINE[v.get("kind")][1] - 3.0
	var throws: Array = [
		[v, "nose", Vector2(half.x + 50.0, 0), Vector2.LEFT, half.x],
		[v, "tail", Vector2(-half.x - 50.0, 0), Vector2.RIGHT, half.x],
	]
	for along: float in [0.0, past, -past]:
		var from := Vector2(along, half.y + 50.0)
		throws.append([v, "flank at %.0f px" % along, from, Vector2.UP, half.y])
	return throws


## A grenade set rolling on the floor for `throw`.
func _rolled(t: TestContext, throw: Array) -> Object:
	var from: Vector2 = (throw[0] as Node2D).global_position + throw[2]
	var flight := GrenadeArc.flight_for({}, PhysicsLayers.TWIN_ALL)
	flight.place(from, TwinProbe.top_at(t, from) + GRENADE)
	flight.velocity = (throw[3] as Vector2) * ROLL
	return flight


func _lay_street(t: TestContext) -> void:
	for i in LANES.size():
		var corner := _origin(i) + Vector2(0, -250)
		for k in 2:
			var from: float = [0.0, KERB_AT][k]
			var key := "sidewalk" if LANES[i][1 + k] == Street.PAVEMENT else "asphalt"
			var rect := Rect2(
				corner + Vector2(from, 0),
				Vector2([KERB_AT, 3000.0 - KERB_AT][k], 500),
			)
			Street.lay(t, rect, key, "Slab%d_%d" % [i, k])


## Road with pavement ahead of the nose or along the left side of each straddling vehicle, placed
## there and left to settle.
func _straddle(t: TestContext) -> void:
	for i in STRADDLING.size():
		var at := AT + Vector2(900 * i, -2000)
		var cell := Rect2(at - Vector2(400, 400), Vector2(800, 800))
		var pavement := Rect2(cell.position, Vector2(800, 400))
		var road := Rect2(at - Vector2(400, 0), Vector2(800, 400))
		if STRADDLING[i][1] == "nose":
			pavement = Rect2(Vector2(at.x, cell.position.y), Vector2(400, 800))
			road = Rect2(cell.position, Vector2(400, 800))
		Street.lay(t, pavement, "sidewalk", "Up%d" % i)
		Street.lay(t, road, "asphalt", "Down%d" % i)
		await t.frames(2)
		await VehicleRide.move_vehicle(t, t.vehicle(_straddler(i)) as Node2D, at, 0.0)
	await t.seconds(3.0)


## Each braked lane's vehicle is set so that its leading wheel meets the kerb halfway through its
## braking distance (30 px short of it for the ones not braked), its driver in.
func _place(t: TestContext) -> bool:
	for i in LANES.size():
		var kind: StringName = LANES[i][0]
		var v := t.vehicle(_id(i)) as Node2D
		var short := 30.0
		if LANES[i][4]:
			short = LANES[i][3] * LANES[i][3] / (4.0 * BRAKES[kind])
		var x := KERB_AT - short - Street.reach(kind, 0.0, true)
		await VehicleRide.move_vehicle(t, v, _origin(i) + Vector2(x, 0), 0.0)
		if LANES[i][4]:
			await VehicleRide.place(t, _driver(i), VehicleFrame.stand_point(v, &"front_left"))
			t.puppet(_driver(i)).use()
	var seated := func() -> bool:
		return range(LANES.size()).all(
			func(i): return not LANES[i][4] or t.actor(_driver(i)).use.is_in_vehicle())
	return t.require(await t.until(seated, 8.0), "premise: every driver gets in")


## Every lane rolls into its kerb at its pace, the drivers braking with all they have, and the hull
## meets no floor on the way.
func _brake_into_kerbs(t: TestContext) -> void:
	var clear: Array[bool] = []
	var crossed: Array[bool] = []
	for i in LANES.size():
		clear.append(true)
		crossed.append(false)
		t.vehicle(_id(i)).set("linear_velocity", Vector2(LANES[i][3], 0))
		if LANES[i][4]:
			t.puppet(_driver(i)).drive(-1.0, 0.0, false)
	for _frame in 120:
		await t.frames(1)
		for i in LANES.size():
			var v := t.vehicle(_id(i)) as Node2D
			clear[i] = clear[i] and Street.clear_of_floors(t, v)
			var front := v.global_position.x + Street.reach(LANES[i][0], 0.0, true)
			crossed[i] = crossed[i] or front - _origin(i).x > KERB_AT
			if LANES[i][4] and v.speed() < 20.0:
				t.puppet(_driver(i)).drive(0.0, 0.0, false)
	for i in LANES.size():
		var what := "the %s braking from %.0f px/s" % [LANES[i][0], LANES[i][3]]
		if not LANES[i][4]:
			what = "the %s crossing at %.0f px/s" % [LANES[i][0], LANES[i][3]]
		t.check(crossed[i], "premise: %s meets the kerb" % what)
		t.check(clear[i], "%s keeps its hull out of the floors" % what)
