extends GameTest
## V13 (#360): a car or van with one wheel on the pavement and on a dead body or a fallen door there
## (9 px over its other wheels, on the road) asks to lean further than its tilt cap lets it. Held at
## the cap it still comes to rest: asleep within a few seconds of being woken there or of rolling
## to a stop there, not moving, idle, its outline read once and no nav re-bake after.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const FLOOR := Rect2(6000, 6000, 2700, 1800)
const CELL := Vector2(900, 900)
## Where each vehicle's middle is to rest, in its cell.
const SPOT := Vector2(450, 450)
## Each case: kind, what lies under its front right wheel, whether it rolls there (else it is set
## there and woken).
const CASES := [
	[&"car", "body", false],
	[&"van", "body", false],
	[&"car", "door", false],
	[&"van", "door", false],
	[&"car", "body", true],
	[&"van", "door", true],
]
## The front right wheel's place in `suspension.ground`.
const FRONT_RIGHT := 1
## How far (px) a rolling vehicle starts short of its spot.
const ROLL := 100.0
## The raised wheel stands this much (px) over the others at least: the kerb and the thing's 6 px.
const RAISED := 8.8
## How long (s) they are given to come to rest, and then watched.
const SETTLE := 6.0
const WATCH := 4.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle held at its tilt cap sleeps",
		"description": "Cars and vans with one wheel up a kerb and on a dead body or a fallen door "
			+ "lean as far as they may, sleep there and cause no further nav re-bake.",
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
		await VehicleRide.move_vehicle(t, v, _origin(i) + SPOT - short, 0.0)
		v.set("sleeping", false)
		if CASES[i][2]:
			v.set("linear_velocity", Vector2(sqrt(2.0 * Street.ROLLING * ROLL), 0.0))
	await t.seconds(SETTLE)
	await _left_alone(t)


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _dead(i: int) -> StringName:
	return StringName("d%d" % i)


func _vehicle(t: TestContext, i: int) -> Node2D:
	return t.vehicle(_id(i)) as Node2D


func _origin(i: int) -> Vector2:
	return FLOOR.position + CELL * Vector2(i % 3, int(i / 3.0))


## Where the front right wheel of case `i` comes to stand.
func _wheel(i: int) -> Vector2:
	var axles: Vector2 = Street.AXLES[CASES[i][0]]
	return _origin(i) + SPOT + Vector2(axles.x, Street.HALF_TRACK[CASES[i][0]])


func _what(i: int) -> String:
	var how := "rolled onto" if CASES[i][2] else "woken on"
	return "the %s %s a %s" % [CASES[i][0], how, CASES[i][1]]


## Each cell: the pavement under the front right wheel alone, the road everywhere else.
func _lay_street(t: TestContext) -> void:
	for i in CASES.size():
		var cell := Rect2(_origin(i), CELL)
		var from := _wheel(i) - Vector2(60, 50)
		Street.lay(t, Rect2(from, cell.end - from), "sidewalk", "Walk%d" % i)
		Street.lay(t, Rect2(cell.position, Vector2(from.x - cell.position.x, CELL.y)), "asphalt",
				"Road%d" % i)
		Street.lay(t, Rect2(from.x, cell.position.y, cell.end.x - from.x, from.y - cell.position.y),
				"asphalt", "Side%d" % i)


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
	var felt := Bumps.felt(_vehicle(t, i))
	var raised: float = felt[FRONT_RIGHT] - Street.ROAD
	var others: float = maxf(felt[0], maxf(felt[2], felt[3])) - Street.ROAD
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
