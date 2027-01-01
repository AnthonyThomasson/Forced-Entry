extends GameTest
## V13 (#360): each drawn wheel of a car and a van stands on the ground under it while the body
## rocks above, parked on a flat road and across a kerb (one wheel up on the pavement) and driving
## up and down one. Read off the drawn mesh: the bottom of each wheel against the floor laid at its
## plan point. Far from the origin, on slabs of `GeneralCatalog.STREET`. A wheel over nothing hangs
## no further than the springs let it, and one pressed up stops short of the body.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const KINDS: Array[StringName] = [&"car", &"van"]
## The spec's numbers: each kind's wheel radius (px).
const RADIUS := { &"car": 15.0, &"van": 17.0 }
## The wheels as the mesh names them.
const WHEELS := ["Wheel_front_left", "Wheel_front_right", "Wheel_rear_left", "Wheel_rear_right"]
## How near its floor a parked vehicle's wheel stands (px): less than a rigid wheel is out by on a
## vehicle with one wheel up a kerb.
const PARKED := 0.25
## And a moving one's.
const MOVING := 0.5
## A wheel this near a kerb's line (px) may stand on either side of it.
const AT_KERB := 3.0
## The pace a driving lane is set rolling at (px/s), its headings, and where its pavement begins
## and ends along x.
const PACE := 300.0
const LANES := { "straight": 0.0, "angled": PI / 6.0 }
const PAVEMENT_FROM := 400.0
const PAVEMENT_TO := 800.0
## How far (px) a wheel can hang below where it stands at ride height: the suspension's droop. It is
## pressed up no further than the hull's underside clears the ground
## (`VehicleSuspensionConfig.clearance`), which the block `OVER` above the body is past.
const HANG := 5.0
const OVER := 10.0
## How high (px above the pavement) the body is put for the wheels' limits.
const RAISED := 10.0
const AT := Vector2(6000, 6000)
const CELL := Vector2(2000, 1600)


func describe() -> Dictionary:
	return {
		"name": "Each drawn wheel follows the ground under it",
		"description": "A car and a van parked on flat road and across a kerb, and driving up and "
			+ "down one: every drawn wheel stands on the floor under it while the body rocks.",
		"tags": ["vehicle", "car", "van", "3d", "mirror", "kerb", "street", "suspension"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 1600, 900), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for k in KINDS.size():
		s.vehicle(_id("flat", KINDS[k]), KINDS[k], Vector2(200 + 600 * k, 200))
		s.vehicle(_id("across", KINDS[k]), KINDS[k], Vector2(200 + 600 * k, 500))
		var n := 0
		for lane: String in LANES:
			s.vehicle(_id(lane, KINDS[k]), KINDS[k], Vector2(200 + 600 * k + 300 * n, 750))
			n += 1


func run(t: TestContext) -> void:
	for kind in KINDS:
		for case: String in ["flat", "across"] + LANES.keys():
			if not Probe.ready(t, _id(case, kind)):
				return
	_lay_parked(t)
	_lay_lanes(t)
	await t.frames(3)
	for k in KINDS.size():
		for case: String in ["flat", "across"]:
			(t.vehicle(_id(case, KINDS[k])) as Node2D).global_position = _spot(case, k)
		for lane: String in LANES:
			var v := t.vehicle(_id(lane, KINDS[k])) as Node2D
			v.global_position = _spot(lane, k)
			v.global_rotation = LANES[lane]
	await t.seconds(3.0)
	var mirror := _mirror(t)
	await t.frames(3)
	_check_parked(t, mirror)
	await _drive(t, mirror)
	for k in KINDS.size():
		await _limits(t, mirror, k)


func _id(case: String, kind: StringName) -> StringName:
	return StringName("%s_%s" % [case, kind])


## Where the vehicle of `case` and the `k`th kind stands (a driving lane's: where it starts).
func _spot(case: String, k: int) -> Vector2:
	var rows: Array = ["flat", "across"] + LANES.keys()
	return AT + CELL * Vector2(k, rows.find(case))


## Where the pavement of a parked-across vehicle's cell begins: a corner of it under the front
## right wheel alone.
func _corner(k: int) -> Vector2:
	return _spot("across", k) + Vector2(20, 20)


func _lay_parked(t: TestContext) -> void:
	for k in KINDS.size():
		var flat := _spot("flat", k)
		Street.lay(t, Rect2(flat - Vector2(400, 300), Vector2(800, 600)), "asphalt", "Flat%d" % k)
		var corner := _corner(k)
		var from := _spot("across", k) - Vector2(400, 300)
		var to := from + Vector2(800, 600)
		Street.lay(t, Rect2(from, Vector2(corner.x - from.x, to.y - from.y)), "asphalt", "A%d" % k)
		Street.lay(t, Rect2(corner.x, from.y, to.x - corner.x, corner.y - from.y), "asphalt",
				"B%d" % k)
		Street.lay(t, Rect2(corner, to - corner), "sidewalk", "Walk%d" % k)


## A driving lane's street: road, a stretch of pavement across it, road.
func _lay_lanes(t: TestContext) -> void:
	for k in KINDS.size():
		for lane: String in LANES:
			var start := _spot(lane, k)
			var edges := [
				start.x - 300.0, start.x + PAVEMENT_FROM, start.x + PAVEMENT_TO, start.x + 1500.0,
			]
			for i in 3:
				var rect := Rect2(edges[i], start.y - 250.0, edges[i + 1] - edges[i], 1300.0)
				var key := "sidewalk" if i == 1 else "asphalt"
				Street.lay(t, rect, key, "%s%d_%d" % [lane.capitalize(), k, i])


## Set the driving lanes rolling and, each frame until all are over both kerbs, hold every drawn
## wheel against the floor under it.
func _drive(t: TestContext, mirror: MeshCarrier) -> void:
	var runs: Array[Dictionary] = []
	for k in KINDS.size():
		for lane: String in LANES:
			var v := t.vehicle(_id(lane, KINDS[k])) as Node2D
			v.set("linear_velocity", Vector2.from_angle(LANES[lane]) * PACE)
			runs.append({
				"id": "%s %s" % [lane, KINDS[k]], "v": v, "kind": KINDS[k],
				"start": _spot(lane, k).x, "worst": 0.0, "where": "", "split": 0, "rocked": 0.0,
			})
	var over := func(r: Dictionary) -> bool:
		return r["v"].global_position.x > r["start"] + PAVEMENT_TO + 200.0
	var frame := 0
	while frame < 600 and not runs.all(over):
		frame += 1
		await t.frames(1)
		mirror.update()
		for run_of: Dictionary in runs:
			_sample(mirror, run_of)
	for run_of: Dictionary in runs:
		t.require(over.call(run_of), "premise: %s drives over both kerbs" % run_of["id"])
		t.require(run_of["split"] > 0,
				"premise: %s has wheels on both floors at once" % run_of["id"])
		t.require(run_of["rocked"] > 0.005, "premise: %s rocks over the kerbs" % run_of["id"])
		t.check(run_of["worst"] <= MOVING, "%s wheels stay on the ground (%.2f px off: %s)"
				% [run_of["id"], run_of["worst"], run_of["where"]])


## One frame of a driving lane: how far each drawn wheel is off its floor.
func _sample(mirror: MeshCarrier, run_of: Dictionary) -> void:
	var v: Node2D = run_of["v"]
	var floors := {}
	for wheel: String in WHEELS:
		var tyre := _tyre(mirror, v, wheel)
		var x: float = _plan(tyre).x - run_of["start"]
		if minf(absf(x - PAVEMENT_FROM), absf(x - PAVEMENT_TO)) < AT_KERB:
			continue
		var walk := x > PAVEMENT_FROM and x < PAVEMENT_TO
		var floor_height := Street.PAVEMENT if walk else Street.ROAD
		floors[floor_height] = true
		var off := absf(_bottom(tyre, run_of["kind"]) - floor_height)
		if off > run_of["worst"]:
			run_of["worst"] = off
			run_of["where"] = "%s %.0f px in" % [wheel, x]
	if floors.size() > 1:
		run_of["split"] += 1
	run_of["rocked"] = maxf(run_of["rocked"], Street.tilt(v))


## The parked flat vehicle put up on blocks: the body `RAISED` up, a block holding the front left
## and rear left wheels' ground level with it, one far above that under the rear right, and nothing
## but the road, far below, under the front right.
func _limits(t: TestContext, mirror: MeshCarrier, k: int) -> void:
	var kind := KINDS[k]
	var v := t.vehicle(_id("flat", kind)) as Node2D
	var body := TwinSpace.leader_of(v)
	var tops := { 0: RAISED, 2: RAISED, 3: RAISED + OVER }
	for i: int in tops:
		var block := _block(t, v.global_position + Street.wheels(kind, 0.0)[i], tops[i])
		body.add_collision_exception_with(block)  # its wheel stands on it, its hull does not
	body.global_position.y = RAISED * RenderConfig.unit
	body.force_update_transform()
	body.wake()
	await t.frames(2)
	mirror.update()
	var press := VehicleSuspensionConfig.clearance
	t.require(press < OVER, "premise: the block is past what the underside clears")
	var travels := { "Wheel_front_left": 0.0, "Wheel_front_right": -HANG,
			"Wheel_rear_left": 0.0, "Wheel_rear_right": press }
	var rig := mirror.mesh_of(v)
	for wheel: String in travels:
		var local := rig.global_transform.affine_inverse() * _tyre(mirror, v, wheel).global_position
		t.expect_near(local.y / RenderConfig.unit - float(RADIUS[kind]), travels[wheel], 1.0,
				"%s %s moved against the body" % [kind, wheel])
	var hanging := _bottom(_tyre(mirror, v, "Wheel_front_right"), kind)
	t.check(hanging > Street.ROAD + 1.0,
			"the %s's wheel over nothing is not stretched to the road (%.1f)" % [kind, hanging])


## A block in the twin space under plan point `at`, its top `top` px above the pavement.
func _block(t: TestContext, at: Vector2, top: float) -> StaticBody3D:
	var block := StaticBody3D.new()
	block.collision_layer = PhysicsLayers.TWIN_WORLD
	block.collision_mask = 0
	var shape := BoxShape3D.new()
	var tall := top - Street.ROAD
	shape.size = Vector3(12.0, tall, 12.0) * RenderConfig.unit
	var holder := CollisionShape3D.new()
	holder.shape = shape
	block.add_child(holder)
	t.world.twin_space().add_child(block)
	block.global_position = PlanSpace.lift(at, top - tall * 0.5)
	block.force_update_transform()
	return block


## A mesh carrier of the test's own, showing the vehicles as the 3D view does.
func _mirror(t: TestContext) -> MeshCarrier:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	VehicleMeshes.register(mirror.registry)
	mirror.carry(t.world)
	return mirror


## The drawn wheel `wheel` of vehicle `v` (the tyre on its pivot).
func _tyre(mirror: MeshCarrier, v: Node, wheel: String) -> Node3D:
	return mirror.mesh_of(v).get_node(wheel).get_child(0) as Node3D


## The plan point of the drawn wheel `tyre`.
func _plan(tyre: Node3D) -> Vector2:
	return Vector2(tyre.global_position.x, tyre.global_position.z) / RenderConfig.unit


## How high (px) the bottom of the drawn wheel `tyre` of a `kind` is.
func _bottom(tyre: Node3D, kind: StringName) -> float:
	return tyre.global_position.y / RenderConfig.unit - float(RADIUS[kind])


func _check_parked(t: TestContext, mirror: MeshCarrier) -> void:
	for k in KINDS.size():
		for case: String in ["flat", "across"]:
			_check_one_parked(t, mirror, case, k)


func _check_one_parked(t: TestContext, mirror: MeshCarrier, case: String, k: int) -> void:
	var kind := KINDS[k]
	var v := t.vehicle(_id(case, kind)) as Node2D
	t.require(Street.asleep(v), "premise: the parked %s %s sleeps" % [case, kind])
	var corner := _corner(k)
	var up := 0
	for wheel: String in WHEELS:
		var tyre := _tyre(mirror, v, wheel)
		var at := _plan(tyre)
		var walk := case == "across" and at.x >= corner.x and at.y >= corner.y
		up += 1 if walk else 0
		t.expect_near(_bottom(tyre, kind), Street.PAVEMENT if walk else Street.ROAD, PARKED,
				"%s %s %s stands on its floor" % [case, kind, wheel])
	t.expect_eq(up, 1 if case == "across" else 0,
			"premise: %s %s has that many wheels on the pavement" % [case, kind])
