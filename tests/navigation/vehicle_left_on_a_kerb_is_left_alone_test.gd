extends GameTest
## V13 meets V10 and V11 (#360, #346): a car and a van driven onto a kerb or a sidewalk and left
## there, and others set down there, come to rest and are left alone: asleep, doing nothing each
## frame, their wheels on their floors, not bouncing, listed as stopped about a second after they
## stop, the stopped vehicles changing once for each driven one from its stop on, and causing no
## further nav re-bake. One set down by a script has made no stop: it is listed at once, settling,
## and changes nothing once it sleeps.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The street: road up to the kerb's line, pavement from it on.
const FLOOR := Rect2(6000, 6000, 3000, 2400)
const KERB_X := 7500.0
## Each case: kind, how far past the kerb its middle is to stand (0: across it), whether it is
## driven there, and its lane's y.
const CASES := [
	[&"car", 0.0, true, 6300.0],
	[&"van", 300.0, true, 6800.0],
	[&"car", 300.0, true, 7300.0],
	[&"van", 0.0, true, 7800.0],
	[&"car", 0.0, false, 8100.0],
]
## The pace it is driven at (px/s), how far short of its spot the brake (S) goes on, and the pace
## it is let go at, to roll to a stop.
const PACE := 100.0
const BRAKE_AT := 25.0
const LET_GO := 6.0
## How long after it stops a vehicle is listed at most (s): the 1 s it must stand and a margin.
const LISTED_BY := 1.6
## How long (s) the maps are given to settle, and then watched.
const SETTLE := 5.0
const WATCH := 8.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle left on a kerb rests and re-bakes nothing",
		"description": "Cars and vans driven or set onto a kerb and a sidewalk and left there "
			+ "sleep without bouncing, idle, and cause no further nav re-bake.",
		"tags": ["navigation", "vehicle", "car", "van", "kerb", "suspension", "sleep", "rebake"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(FLOOR, { "floor": "" })
	s.switch(&"nav.rebake", true)
	for i in CASES.size():
		# parked on the ground near the origin until the street is laid
		s.vehicle(_id(i), CASES[i][0], Vector2(-700 + 300 * i, -700), PI / 2.0)
		if CASES[i][2]:
			s.actor(_driver(i), &"puppet", Vector2(6150, CASES[i][3] - 120))


func run(t: TestContext) -> void:
	var half := Vector2(KERB_X - FLOOR.position.x, FLOOR.size.y)
	Street.lay(t, Rect2(FLOOR.position, half), "asphalt", "Road")
	Street.lay(t, Rect2(Vector2(KERB_X, FLOOR.position.y), half), "sidewalk", "Walk")
	await t.frames(3)
	for i in CASES.size():
		if CASES[i][2]:
			var start := Vector2(KERB_X + CASES[i][1] - 500.0, CASES[i][3])
			await VehicleRide.move_vehicle(t, _vehicle(t, i), start, 0.0)
	await t.seconds(LISTED_BY)
	# the version from each vehicle's stop on, counted until the next one moves off
	var told := _watch_version(t)
	for i in CASES.size():
		if not CASES[i][2]:
			await _set_down(t, i, told)
	for i in CASES.size():
		if CASES[i][2]:
			await _drive_and_leave(t, i, told)
	await t.seconds(SETTLE)
	await _left_alone(t)
	_count_from_here(told, -1)
	for i in CASES.size():
		t.expect_eq(told["rises"].get(i, 0), 1 if CASES[i][2] else 0,
				"%s: the version's rises from its stop to the next one's move" % _what(i))


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _driver(i: int) -> StringName:
	return StringName("d%d" % i)


func _vehicle(t: TestContext, i: int) -> Node2D:
	return t.vehicle(_id(i)) as Node2D


func _what(i: int) -> String:
	var where := "across the kerb" if CASES[i][1] == 0.0 else "on the sidewalk"
	return "the %s %s %s" % [CASES[i][0], "driven" if CASES[i][2] else "set", where]


func _listed(t: TestContext, at: Vector2) -> bool:
	var outlines: Array = t.world.match_handle.nav.stopped_vehicles()["outlines"]
	return outlines.any(
		func(o: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, o)
	)


## Ask for the stopped vehicles every frame from here, as whoever paths round them does:
## `{ version, since, of, rises: { case: how often the version rose while it was counted } }`.
func _watch_version(t: TestContext) -> Dictionary:
	var nav: NavWorld = t.world.match_handle.nav
	var told := { "version": nav.stopped_vehicles()["version"], "of": -1, "rises": {} }
	var ask := func() -> void:
		var version: int = nav.stopped_vehicles()["version"]
		if told["of"] >= 0:
			told["rises"][told["of"]] = (told["rises"].get(told["of"], 0)
					+ version - int(told["version"]))
		told["version"] = version
	t.world.get_tree().physics_frame.connect(ask)
	t.world.tree_exiting.connect(func() -> void: t.world.get_tree().physics_frame.disconnect(ask))
	return told


## Count the version's rises for case `i` from here (-1: for none).
func _count_from_here(told: Dictionary, i: int) -> void:
	told["of"] = i


## Set it down on its spot and count from when it sleeps there.
func _set_down(t: TestContext, i: int, told: Dictionary) -> void:
	var v := _vehicle(t, i)
	_count_from_here(told, -1)
	await VehicleRide.move_vehicle(t, v, Vector2(KERB_X + CASES[i][1], CASES[i][3]), 0.0)
	t.check(
		await t.until(func(): return Street.asleep(v), LISTED_BY),
		"%s comes to rest" % _what(i),
	)
	_count_from_here(told, i)
	await t.seconds(LISTED_BY)


## Its driver takes it to its spot, brakes there, is told how soon it is listed, and leaves it.
func _drive_and_leave(t: TestContext, i: int, told: Dictionary) -> void:
	var v := _vehicle(t, i)
	var id := _driver(i)
	if not t.require(
		await VehicleRide.board_by(t, id, v, &"front_left"), "%s: the driver sits" % _what(i),
	):
		return
	var p := t.puppet(id)
	_count_from_here(told, -1)
	var spot: float = KERB_X + CASES[i][1] - BRAKE_AT
	while v.global_position.x < spot:
		p.drive(1.0 if v.speed() < PACE else 0.0, 0.0, false)
		await t.frames(1)
	while v.speed() > LET_GO:
		p.drive(-1.0, 0.0, false)
		await t.frames(1)
	p.drive(0.0, 0.0, false)
	if not t.require(await t.until(func(): return v.speed() < 1.0, 6.0), "%s stops" % _what(i)):
		return
	_count_from_here(told, i)
	var stopped := t.time
	t.check(
		await t.until(func(): return _listed(t, v.global_position), 4.0)
		and t.time - stopped < LISTED_BY,
		"%s is listed about a second after it stops (%.2f s)" % [_what(i), t.time - stopped],
	)
	t.check(await VehicleRide.exit(t, id), "%s: the driver gets out" % _what(i))


func _left_alone(t: TestContext) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	await t.until(func() -> bool: return not nav.updater.busy(), 6.0)
	var bakes := [0]
	var count := func() -> void: bakes[0] += 1
	nav.updater.rebaked.connect(count)
	var version: int = nav.stopped_vehicles()["version"]
	var reads := NavVehicles.reads
	var heights: Array = []
	var moved: Array = []
	for i in CASES.size():
		var v := _vehicle(t, i)
		var there := "premise: %s stands there (%s)" % [_what(i), v.global_position]
		if not t.require(_on_its_floors(t, i), there):
			return
		t.check(Street.asleep(v), "%s sleeps" % _what(i))
		t.check(not v.is_physics_processing(), "%s does nothing each frame" % _what(i))
		t.check(_listed(t, v.global_position), "%s is listed as stopped" % _what(i))
		heights.append(Street.height(v))
		moved.append(0.0)
	for _frame in int(WATCH * 60):
		await t.frames(1)
		for i in CASES.size():
			moved[i] = maxf(moved[i], absf(Street.height(_vehicle(t, i)) - heights[i]))
	nav.updater.rebaked.disconnect(count)
	for i in CASES.size():
		t.check(moved[i] <= 0.01, "%s does not bounce (%.3f px)" % [_what(i), moved[i]])
		t.check(Street.asleep(_vehicle(t, i)), "%s has not woken" % _what(i))
	t.expect_eq(bakes[0], 0, "re-bakes while they rest")
	t.expect_eq(nav.stopped_vehicles()["version"], version, "the stopped vehicles' version")
	t.expect_eq(NavVehicles.reads, reads, "reads of their outlines")


## Whether it stands as its case says: across the kerb, wheels on both floors; else all on the
## pavement.
func _on_its_floors(t: TestContext, i: int) -> bool:
	var floors := Street.floors_under(
		_vehicle(t, i), func(p: Vector2) -> bool: return p.x >= KERB_X)
	if CASES[i][1] == 0.0:
		return floors.has(Street.ROAD) and floors.has(Street.PAVEMENT)
	return floors.all(func(f: float) -> bool: return f == Street.PAVEMENT)
