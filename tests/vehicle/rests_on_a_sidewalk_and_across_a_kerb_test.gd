extends GameTest
## V13 (#360): parked on the pavement, on the road or across the kerb, a car or van settles on its
## wheels and sleeps: put there by a script, or spawned asleep over a road a kerb below where it is
## built, its wheels find their floors, it tilts to them and lies still without bouncing. There it
## is at rest as any parked vehicle is (V11): it does nothing each frame, its drawn wheels stand on
## the floors under them and the skirt under its hull is where it is.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Drawn := preload("res://tests/_vehicle/drawn_wheel_probe.gd")
const AT := Vector2(6000, 6000)
const CELL := Vector2(1400, 1400)
## Where the kerb is in each cell, and the cell's size.
const KERB := Vector2(600, 600)
const SIZE := Vector2(1200, 1200)
## Each case: kind, the pavement's extent in its cell, where it stands (from the kerb) and its
## heading, and whether it is spawned there rather than moved there. The road is the rest of the
## cell, a kerb below the pavement. `ALONG` puts the pavement over the car's left (-y), `ACROSS`
## over its nose (+x), `NONE` nowhere, `ALL` everywhere, `CORNER` under its front right wheel alone
## (the one case where the body's tilt alone does not put every wheel on its floor).
const ALONG := Rect2(0, 0, 1200, 600)
const ACROSS := Rect2(600, 0, 600, 1200)
const ALL := Rect2(0, 0, 1200, 1200)
const NONE := Rect2()
const CORNER := Rect2(620, 620, 580, 580)
const CASES := [
	[&"car", NONE, Vector2.ZERO, 0.0, true],
	[&"van", NONE, Vector2.ZERO, 0.0, true],
	[&"car", ALL, Vector2.ZERO, 0.0, false],
	[&"van", ALL, Vector2.ZERO, 0.0, false],
	[&"car", ALONG, Vector2.ZERO, 0.0, false],
	[&"van", ALONG, Vector2.ZERO, 0.0, false],
	[&"car", ACROSS, Vector2.ZERO, 0.0, false],
	[&"van", ACROSS, Vector2.ZERO, 0.0, false],
	[&"car", ALONG, Vector2(0, 10), 0.3, false],
	[&"van", ACROSS, Vector2(-10, 0), PI / 4.0, false],
	[&"car", CORNER, Vector2.ZERO, 0.0, false],
	[&"van", CORNER, Vector2.ZERO, 0.0, false],
]
const SETTLE := 5.0
const LOOK := 2.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle rests on a sidewalk and across a kerb",
		"description": "Cars and vans put (or spawned asleep) on the road, the pavement and across "
			+ "the kerb settle on their wheels, tilted as the floors lie, and sleep.",
		"tags": ["vehicle", "car", "van", "3d", "kerb", "suspension", "sleep", "street"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 3000, 2600), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for i in CASES.size():
		if not CASES[i][4]:
			s.vehicle(_id(i), CASES[i][0], Vector2(200 + 450 * (i % 6), 250 + 600 * int(i / 6.0)))


func run(t: TestContext) -> void:
	_lay_street(t)
	await t.frames(3)
	# the 3D view looks on while they are put there, as a match's does
	var mirror := Drawn.mirror(t)
	var vehicles := await _place(t)
	await t.seconds(SETTLE)
	var looks: Array[Dictionary] = []
	for i in CASES.size():
		var v := vehicles[i]
		t.check(Street.asleep(v), "%s is asleep" % _what(i))
		t.check(not v.is_physics_processing(), "%s does nothing each frame" % _what(i))
		looks.append({ "height": Street.height(v), "moved": 0.0 })
	for _frame in int(LOOK * 60):
		await t.frames(1)
		for i in CASES.size():
			looks[i]["moved"] = maxf(
				looks[i]["moved"], absf(Street.height(vehicles[i]) - looks[i]["height"]))
	for i in CASES.size():
		_judge(t, i, vehicles[i], looks[i])
		_judge_drawn(t, i, vehicles[i], mirror)


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % 4, int(i / 4.0))


func _what(i: int) -> String:
	var floors := { NONE: "on the road", ALL: "on the pavement", ALONG: "with its left side on the "
		+ "pavement", ACROSS: "with its nose on the pavement",
		CORNER: "with one wheel on the pavement" }
	var turned := " turned %.1f" % CASES[i][3] if CASES[i][3] != 0.0 else ""
	var spawned := " (spawned)" if CASES[i][4] else ""
	return "the %s %s%s%s" % [CASES[i][0], floors[CASES[i][1]], turned, spawned]


## Each cell's floors: the road all over it, and the pavement over its share of it, as slabs that
## do not overlap.
func _lay_street(t: TestContext) -> void:
	for i in CASES.size():
		var pavement: Rect2 = CASES[i][1]
		var slabs := { "sidewalk": [], "asphalt": [] }
		if pavement == NONE:
			slabs["asphalt"] = [Rect2(Vector2.ZERO, SIZE)]
		elif pavement == ALL:
			slabs["sidewalk"] = [Rect2(Vector2.ZERO, SIZE)]
		elif pavement == CORNER:
			slabs["sidewalk"] = [pavement]
			slabs["asphalt"] = [
				Rect2(0, 0, CORNER.position.x, SIZE.y),
				Rect2(CORNER.position.x, 0, CORNER.size.x, CORNER.position.y),
			]
		elif pavement == ALONG:
			slabs["sidewalk"] = [pavement]
			slabs["asphalt"] = [Rect2(0, KERB.y, SIZE.x, SIZE.y - KERB.y)]
		else:
			slabs["sidewalk"] = [pavement]
			slabs["asphalt"] = [Rect2(0, 0, KERB.x, SIZE.y)]
		for key: String in slabs:
			for rect: Rect2 in slabs[key]:
				var placed := Rect2(rect.position + _origin(i), rect.size)
				Street.lay(t, placed, key, "Slab%d_%s" % [i, key])


## Move the placed vehicles to their cases and spawn the others there.
func _place(t: TestContext) -> Array[Node2D]:
	var vehicles: Array[Node2D] = []
	for i in CASES.size():
		var at: Vector2 = _origin(i) + KERB + CASES[i][2]
		if CASES[i][4]:
			var scene: PackedScene = load("res://scenes/vehicle/%s.tscn" % CASES[i][0])
			var made := scene.instantiate() as Node2D
			made.position = t.world.to_local(at)
			t.world.add_child(made)
			vehicles.append(made)
		else:
			var v := t.vehicle(_id(i)) as Node2D
			await VehicleRide.move_vehicle(t, v, at, CASES[i][3])
			vehicles.append(v)
	await t.frames(3)
	return vehicles


func _judge(t: TestContext, i: int, v: Node2D, look: Dictionary) -> void:
	var what := _what(i)
	var origin := _origin(i)
	var pavement: Rect2 = CASES[i][1]
	var on_pavement := func(point: Vector2) -> bool: return pavement.has_point(point - origin)
	var floors := Street.floors_under(v, on_pavement)
	if not _judge_wheels(t, what, v, floors):
		return
	var mean: float = (floors[0] + floors[1] + floors[2] + floors[3]) / 4.0
	t.expect_near(look["height"], mean, 0.4, "%s rides at its wheels' floors' height" % what)
	_judge_lean(t, what, v, floors)
	t.check(look["moved"] <= 0.01, "%s lies still asleep (%.3f px)" % [what, look["moved"]])
	t.check(Street.asleep(v), "%s has not woken" % what)
	t.check(Street.clear_of_floors(t, v), "%s holds its hull out of the floor" % what)


## Every wheel touches and reads the floor under it (false: the vehicle has no suspension).
func _judge_wheels(t: TestContext, what: String, v: Node2D, floors: Array) -> bool:
	var suspension := Street.suspension(v)
	if not t.require(suspension != null, "%s has a suspension" % what):
		return false
	var touching: Array = suspension.get(&"touching")
	var ground: PackedFloat64Array = suspension.get(&"ground")
	for k in 4:
		t.check(touching[k] and absf(ground[k] - floors[k]) < 0.1,
			"%s wheel %d rests on its floor (%.2f against %.1f)" % [what, k, ground[k], floors[k]])
	return true


## It rolls and pitches as its wheels' floors (front left, front right, rear left, rear right) lie.
func _judge_lean(t: TestContext, what: String, v: Node2D, floors: Array) -> void:
	var wheels := Street.wheels(v.get("kind"), 0.0)
	# the floors' heights: left and right of it, then front and rear
	var sides := Vector2(floors[0] + floors[2], floors[1] + floors[3]) * 0.5
	var ends := Vector2(floors[0] + floors[1], floors[2] + floors[3]) * 0.5
	var rolled := atan((sides.x - sides.y) / (wheels[1].y - wheels[0].y))
	var pitched := atan((ends.x - ends.y) / (wheels[0].x - wheels[2].x))
	t.expect_near(rad_to_deg(Street.roll(v)), rad_to_deg(rolled), 0.35,
		"%s rolls as its floors lie" % what)
	t.expect_near(rad_to_deg(Street.pitch(v)), rad_to_deg(pitched), 0.35,
		"%s pitches as its floors lie" % what)


## Its drawn wheels stand on the floors under them, as last looked at when it came to rest, and the
## skirt is under the hull.
func _judge_drawn(t: TestContext, i: int, v: Node2D, mirror: MeshCarrier) -> void:
	var what := _what(i)
	var origin := _origin(i)
	var pavement: Rect2 = CASES[i][1]
	for wheel: String in Drawn.WHEELS:
		var tyre := Drawn.tyre(mirror, v, wheel)
		var at := Drawn.plan(tyre) - origin
		var floor_height := Street.PAVEMENT if pavement.has_point(at) else Street.ROAD
		t.expect_near(Drawn.bottom(tyre, v.get("kind")), floor_height, Drawn.PARKED,
				"%s: the drawn %s stands on its floor" % [what, wheel])
	var lead := TwinSpace.leader_of(v)
	var skirt := lead.get_node(^"Skirt") as StaticBody3D
	var stands: Transform3D = PhysicsServer3D.body_get_state(
			skirt.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
	t.check(stands.is_equal_approx(lead.global_transform), "%s: the skirt is under its hull" % what)
