extends GameTest
## V13 (#360): a car or van with one wheel on the pavement and on a dead body or a fallen door there
## (9 px over its other wheels, on the road) asks to lean further than its tilt cap lets it. Held at
## the cap it still comes to rest, whichever way it heads and whichever wheel is up: asleep within a
## few seconds of being woken there or of rolling to a stop there, not moving, idle, its outline
## read once and no nav re-bake after. The body gone from under the wheel, woken, it leans only as
## the kerb asks and sleeps again.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const FLOOR := Rect2(6000, 6000, 2700, 2700)
const CELL := Vector2(900, 900)
## Where each vehicle's middle is to rest, in its cell.
const SPOT := Vector2(450, 450)
## Each case: kind, what lies under its raised wheel, whether it rolls there (else it is set there
## and woken), its heading (rad; 0 for one that rolls) and that wheel's place in `suspension.ground`
## (front left and right, rear left and right).
const CASES := [
	[&"car", "body", false, 0.0, 1],
	[&"van", "body", false, 0.0, 1],
	[&"car", "door", false, 0.0, 1],
	[&"van", "door", false, 0.0, 1],
	[&"car", "body", true, 0.0, 1],
	[&"van", "door", true, 0.0, 1],
	[&"car", "body", false, 2.4, 2],
	[&"van", "body", false, -2.2, 0],
]
## The case whose body is then taken away.
const CLEARED := 0
## How far (px) a rolling vehicle starts short of its spot.
const ROLL := 100.0
## The raised wheel stands this much (px) over the others at least: the kerb and the thing's 6 px.
const RAISED := 8.8
## The kerb alone (px).
const KERB := 3.0
## How long (s) they are given to come to rest, and then watched.
const SETTLE := 6.0
const WATCH := 4.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle held at its tilt cap sleeps",
		"description": "Cars and vans with one wheel up a kerb and on a dead body or a fallen door "
			+ "lean as far as they may, sleep there and cause no further nav re-bake; one levels "
			+ "once the body is gone.",
		"tags": ["vehicle", "car", "van", "3d", "kerb", "suspension", "body", "door", "sleep",
				"rebake"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(FLOOR, { "floor": "" })
	s.switch(&"nav.rebake", true)
	for i in CASES.size():
		# parked on the ground near the origin until the street is laid
		s.vehicle(_id(i), CASES[i][0], Vector2(-700 + 280 * i, -700), PI / 2.0)
		if CASES[i][1] == "body":
			s.actor(_dead(i), &"puppet", _origin(i) + Vector2(150, 150))


func run(t: TestContext) -> void:
	_lay_street(t)
	await t.frames(3)
	if not await _lay_things(t):
		return
	for i in CASES.size():
		var v := _vehicle(t, i)
		var short := Vector2(ROLL if CASES[i][2] else 0.0, 0.0)
		await VehicleRide.move_vehicle(t, v, _origin(i) + SPOT - short, CASES[i][3])
		v.set("sleeping", false)
		if CASES[i][2]:
			v.set("linear_velocity", Vector2(sqrt(2.0 * Street.ROLLING * ROLL), 0.0))
	await t.seconds(SETTLE)
	await _left_alone(t)
	await _body_goes(t, CLEARED)


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _dead(i: int) -> StringName:
	return StringName("d%d" % i)


func _vehicle(t: TestContext, i: int) -> Node2D:
	return t.vehicle(_id(i)) as Node2D


func _origin(i: int) -> Vector2:
	return FLOOR.position + CELL * Vector2(i % 3, int(i / 3.0))


## Where the raised wheel of case `i` comes to stand.
func _wheel(i: int) -> Vector2:
	return _origin(i) + SPOT + Street.wheels(CASES[i][0], CASES[i][3])[CASES[i][4]]


func _what(i: int) -> String:
	var how := "rolled onto" if CASES[i][2] else "woken on"
	return "the %s %s a %s" % [CASES[i][0], how, CASES[i][1]]


## Each cell: the pavement under the raised wheel alone, from beside it to the corner the wheel
## points to, the road everywhere else.
func _lay_street(t: TestContext) -> void:
	for i in CASES.size():
		var out := (_wheel(i) - _origin(i) - SPOT).sign()
		var from := _wheel(i) - out * Vector2(60, 50)
		var far := _origin(i) + CELL * (out + Vector2.ONE) / 2.0
		var near := _origin(i) * 2.0 + CELL - far
		Street.lay(t, _between(from, far), "sidewalk", "Walk%d" % i)
		Street.lay(t, _between(near, Vector2(from.x, far.y)), "asphalt", "Road%d" % i)
		Street.lay(t, _between(Vector2(from.x, near.y), Vector2(far.x, from.y)), "asphalt",
				"Side%d" % i)


func _between(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, Vector2.ZERO).expand(b)


## A dead body, or a door knocked down flat, where each raised wheel is to stand.
func _lay_things(t: TestContext) -> bool:
	var actors: Array = []
	var targets: Array = []
	var doors: Array[Door] = []
	for i in CASES.size():
		if CASES[i][1] == "body":
			actors.append(t.actor(_dead(i)))
			targets.append(_wheel(i))
		else:
			doors.append(Bumps.hang_door(t, _wheel(i) - Vector2(40, 0), "Door%d" % i))
	await t.frames(3)
	for door in doors:
		door.take_damage(10_000.0)
	if not await Bumps.lay_dead(t, actors, targets):
		return false
	var flat := func() -> bool: return doors.all(func(d): return Bumps.lies_flat(d))
	return t.require(await t.until(flat, 8.0), "premise: every door falls flat")


## It asks to lean further than it does, and leans as far as its suspension lets it that way.
func _held_at_its_cap(t: TestContext, i: int) -> bool:
	var felt := Array(Bumps.felt(_vehicle(t, i)))
	var raised: float = float(felt.pop_at(CASES[i][4])) - Street.ROAD
	var others: float = float(felt.max()) - Street.ROAD
	if not t.require(raised >= RAISED and absf(others) < 0.1,
			"premise: %s has one wheel %.2f px up" % [_what(i), raised]):
		return false
	var asked := _asked(CASES[i][0], raised)
	var tilt := Street.tilt(_vehicle(t, i))
	var cap := _cap_that_way(_vehicle(t, i))
	return t.require(asked - tilt > deg_to_rad(0.5) and absf(tilt - cap) < deg_to_rad(0.05),
			"premise: %s is held at its cap (%.2f deg, cap %.2f, asked %.2f)"
				% [_what(i), rad_to_deg(tilt), rad_to_deg(cap), rad_to_deg(asked)])


## The lean (rad) a `kind`'s floors ask of it with one wheel `raised` px over the other three.
func _asked(kind: StringName, raised: float) -> float:
	var axles: Vector2 = Street.AXLES[kind]
	return Vector2(atan(raised / (2.0 * (axles.x - axles.y))),
			atan(raised / (4.0 * float(Street.HALF_TRACK[kind])))).length()


## The cap (rad) on the way `v` leans now.
func _cap_that_way(v: Node) -> float:
	var basis := TwinSpace.leader_of(v).global_transform.basis
	var up := basis.y.normalized()
	# the way its top tips, in its own frame
	var tipped := basis.inverse() * Vector3(up.x, 0.0, up.z)
	return Street.suspension(v).cap_toward(Vector2(tipped.x, tipped.z).normalized())


## The body under case `i`'s wheel gone and the vehicle woken, it leans as its wheel's kerb alone
## asks, and sleeps.
func _body_goes(t: TestContext, i: int) -> void:
	var v := _vehicle(t, i)
	var held := Street.tilt(v)
	t.actor(_dead(i)).queue_free()
	await t.frames(2)
	v.set("sleeping", false)
	await t.seconds(SETTLE)
	var raised: float = float(Bumps.felt(v)[CASES[i][4]]) - Street.ROAD
	if not t.require(absf(raised - KERB) < 0.1,
			"premise: only the kerb is under the wheel (%.2f px)" % raised):
		return
	var lean := Street.tilt(v)
	var asked := _asked(CASES[i][0], KERB)
	t.check(held - lean > deg_to_rad(0.5) and absf(lean - asked) < deg_to_rad(0.3),
			"the body gone, it levels to the kerb's lean (%.2f deg from %.2f)"
				% [rad_to_deg(lean), rad_to_deg(held)])
	t.check(Street.asleep(v), "and sleeps again")


func _left_alone(t: TestContext) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	await t.until(func() -> bool: return not nav.updater.busy(), 6.0)
	var bakes := [0]
	var count := func() -> void: bakes[0] += 1
	nav.updater.rebaked.connect(count)
	var version: int = nav.stopped_vehicles()["version"]
	var reads := NavVehicles.reads
	var poses: Array = []
	var moved: Array = []
	var awake: Array = []
	for i in CASES.size():
		if not _held_at_its_cap(t, i):
			return
		poses.append(TwinSpace.leader_of(_vehicle(t, i)).global_transform)
		moved.append(0.0)
		awake.append(0)
	for _frame in int(WATCH * 60):
		await t.frames(1)
		# as whoever paths round them asks, every frame
		nav.stopped_vehicles()
		for i in CASES.size():
			var pose: Transform3D = TwinSpace.leader_of(_vehicle(t, i)).global_transform
			moved[i] = maxf(moved[i], pose.origin.distance_to(poses[i].origin) / RenderConfig.unit
					+ pose.basis.y.angle_to(poses[i].basis.y) * 100.0)
			awake[i] += int(not Street.asleep(_vehicle(t, i)))
	nav.updater.rebaked.disconnect(count)
	for i in CASES.size():
		t.check(awake[i] == 0, "%s sleeps (awake %d frames of %d)" % [_what(i), awake[i],
				int(WATCH * 60)])
		t.check(moved[i] <= 0.01, "%s lies still (%.3f px)" % [_what(i), moved[i]])
		t.check(not _vehicle(t, i).is_physics_processing(), "%s does nothing each frame" % _what(i))
	t.expect_eq(bakes[0], 0, "re-bakes while they rest")
	t.expect_eq(nav.stopped_vehicles()["version"], version, "the stopped vehicles' version")
	t.expect_eq(NavVehicles.reads, reads, "reads of their outlines")
