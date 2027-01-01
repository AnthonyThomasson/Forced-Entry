extends GameTest
## Security checkpoints (#344), the hardware at the arm: with the arms down and the gate shut, the
## arms, gate, posts, booth, barriers and fence leave a walker no way through anywhere across the
## opening (the unseen line aside); none of them stands on the driving lanes, in the gate's swing or
## on a published point or the walkers' link; open, the gate and lanes are clear. At all eight
## places, with the booth on either side. The solid pieces are found by their class,
## `CheckpointSolid`.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 1
const PARKED := Vector2(-600, -600)
## A walker's radius and half a car's width (px).
const WALKER := 14.0
const CAR_HALF := 55.0
## Where the columns that try the opening start and end (own y), and how far apart they are.
const FROM_Y := -230.0
const TO_Y := -430.0
const STEP := 4.0
## The barriers along the road's edges, from the picked look: `[name, 1 the booth's side or -1 the
## other, how far past the arms' line toward the city, its length]`, px. Their middles stand
## `BARRIER_OUT` past the driving lanes, their length along the road.
const BARRIERS := [
	["exit_barrier_0", 1, -105.0, 60.0],
	["exit_barrier_1", 1, -173.0, 60.0],
	["city_barrier_0", -1, 250.0, 56.0],
	["city_barrier_1", -1, 184.0, 56.0],
	["city_barrier_2", -1, 118.0, 56.0],
]
const BARRIER_OUT := 16.0
## A run of fence shorter than this (px) is a stray stub, not a fence.
const STUB := 4.0
## A leaf's length, and how far it swings (rad), as the brief and interface 31 say.
const LEAF := 44.0
const SWING := 1.6


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's hardware closes its opening and stands off everyone's way",
		"description": "Shut, no walker gets through anywhere across the opening; no piece stands "
			+ "on a lane, in the gate's swing or on a published point; open, the gate and lanes "
			+ "are clear.",
		"tags": ["worldgen", "district", "checkpoint", "arm", "gate", "barrier"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.set_static(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", PARKED + Vector2(0, -300), civilian)
	s.actor(&"driver", &"puppet", PARKED + Vector2(300, 0), civilian)
	s.vehicle(&"car", &"car", PARKED)


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
		await t.frames(3)
		for checkpoint: Checkpoint in _built(district):
			var record := checkpoint.record
			await _check(t, checkpoint, car, "side %d, place %d" % [side, record["place"]])
		district.queue_free()
		await t.frames(2)


func _check(t: TestContext, checkpoint: Checkpoint, car: Node, at: String) -> void:
	var record := checkpoint.record
	var solids := checkpoint.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is CheckpointSolid,
	)
	if not t.check(solids.size() > 0, "%s: no solid piece stands" % at):
		return
	_check_closed(t, at, checkpoint)
	_check_stands_clear(t, at, record, solids)
	_check_edge_barriers(t, at, checkpoint)
	for solid: Node2D in solids:
		if solid.kind == &"fence":
			t.check(
				solid.size.x >= STUB,
				"%s: %s is a %.0f px stub" % [at, solid.name, solid.size.x],
			)
	for part: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		part.request_open(car)
	checkpoint.gate.request_open(t.actor(&"walker"))
	await t.seconds(1.2)
	_check_open(t, at, checkpoint)


## Each barrier along the road's edges stands where the record puts it.
func _check_edge_barriers(t: TestContext, at: String, checkpoint: Checkpoint) -> void:
	var record := checkpoint.record
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	for row: Array in BARRIERS:
		var barrier := checkpoint.get_node_or_null(String(row[0])) as Node2D
		if not t.check(barrier != null, "%s: there is a %s" % [at, row[0]]):
			continue
		var x := float(row[1]) * float(record["side"]) * (float(record["half"]) + BARRIER_OUT)
		var due := Vector2(x, float(record["arm_y"]) + float(row[2]))
		var stood: Vector2 = back * barrier.global_position
		t.check(stood.distance_to(due) < 0.5, "%s: %s at %v, due %v" % [at, row[0], stood, due])
		t.expect_near(barrier.get("size").x, row[3], 0.5, "%s: %s's length" % [at, row[0]])
		var along := back.basis_xform(barrier.global_transform.x)
		t.check(absf(along.y) > 0.99, "%s: %s runs along the road" % [at, row[0]])


## Arms down, gate shut: every column across the opening is stopped.
func _check_closed(t: TestContext, at: String, checkpoint: Checkpoint) -> void:
	var record := checkpoint.record
	var through: Array = []
	var x: float = record["left"] + WALKER + 1.0
	while x <= float(record["right"]) - WALKER - 1.0:
		if not _blocked(checkpoint, x, WALKER * 2.0):
			through.append(x)
		x += STEP
	t.check(through.is_empty(), "%s: a walker gets through at x %s" % [at, through.slice(0, 8)])


## Open: the gate's way and each driving lane are clear of everything.
func _check_open(t: TestContext, at: String, checkpoint: Checkpoint) -> void:
	var record := checkpoint.record
	var gate: Dictionary = record["gate"]
	var door: float = (gate["from"] + gate["to"]) * 0.5
	t.check(not _blocked(checkpoint, door, WALKER * 2.0), "%s: the open gate is blocked" % at)
	var lane: float = float(record["half"]) * 0.5
	for x: float in [-lane, lane]:
		t.check(not _blocked(checkpoint, x, CAR_HALF * 2.0), "%s: the lane at %d is blocked" % [
			at, x,
		])


## Whether a thing `width` px across, standing from the floor, is stopped moving from `FROM_Y` to
## `TO_Y` along own `x`, by anything but the unseen line and characters.
func _blocked(checkpoint: Checkpoint, x: float, width: float) -> bool:
	var frame: Transform2D = checkpoint.record["frame"]
	var box := BoxShape3D.new()
	box.size = Vector3(width, 50.0, 2.0) * RenderConfig.unit
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = PhysicsLayers.TWIN_WORLD | PhysicsLayers.TWIN_VEHICLE
	var turn := frame.get_rotation()
	query.transform = PlanSpace.lift_transform(Transform2D(turn, frame * Vector2(x, FROM_Y)), 30.0)
	query.motion = PlanSpace.lift(frame.basis_xform(Vector2(0.0, TO_Y - FROM_Y)), 0.0)
	var space := TwinSpace.space_of(checkpoint)
	var car := checkpoint.get_tree().get_nodes_in_group(&"vehicles")
	query.exclude = car.map(
		func(v: Node) -> RID: return (TwinSpace.twin_for(v) as CollisionObject3D).get_rid(),
	)
	return space.cast_motion(query)[0] < 1.0


## No solid piece that stops a mover stands on a lane (with room for a car centred in it), in the
## gate's swing or within a walker of a published point or the link.
func _check_stands_clear(t: TestContext, at: String, record: Dictionary, solids: Array) -> void:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var half: float = record["half"]
	var lanes := maxf(half, half * 0.5 + CAR_HALF)
	var walked := _walked(record)
	var swing := _swing(record)
	for solid: Node2D in solids:
		var twin := TwinSpace.twin_for(solid) as CollisionObject3D
		if twin == null:
			t.check(false, "%s: %s has no twin" % [at, solid.name])
			continue
		if twin.collision_layer & (PhysicsLayers.TWIN_WORLD | PhysicsLayers.TWIN_VEHICLE) == 0:
			continue
		for i in twin.get_child_count():
			var holder := twin.get_child(i) as CollisionShape3D
			if holder == null:
				continue
			var feet := back * TwinShapes.footprint_of(holder.shape, holder.global_transform)
			var near := INF
			for point in feet:
				near = minf(near, absf(point.x))
			t.check(near >= lanes - 0.1, "%s: %s stands %.1f from the middle, under %.1f" % [
				at, solid.name, near, lanes,
			])
			if solid.kind != &"gate_post":
				t.check(Geometry2D.intersect_polygons(feet, swing).is_empty(),
					"%s: %s stands in the gate's swing" % [at, solid.name])
			_check_off_way(t, at, solid, feet, walked)


## `feet` leaves a walker's room to every point of `walked`.
func _check_off_way(
	t: TestContext,
	at: String,
	solid: Node,
	feet: PackedVector2Array,
	walked: Array,
) -> void:
	for point: Vector2 in walked:
		if _within(feet, point, WALKER - 0.1):
			t.check(false, "%s: %s stands on the walkers' way at %v" % [at, solid.name, point])
			return


## Where walkers stand and pass, own frame: the published points and along the link.
func _walked(record: Dictionary) -> Array:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var walked: Array = []
	for point: Vector2 in (record["points"]["people"] as Dictionary).values():
		walked.append(back * point)
	var path: PackedVector2Array = record["link"]["path"]
	for i in path.size() - 1:
		var along := 0.0
		while along < path[i].distance_to(path[i + 1]):
			walked.append(back * path[i].move_toward(path[i + 1], along))
			along += STEP
	return walked


## The ground the gate's leaf sweeps, own frame.
func _swing(record: Dictionary) -> PackedVector2Array:
	var gate: Dictionary = record["gate"]
	var side: int = record["side"]
	var hinge := Vector2(
		maxf(gate["from"], gate["to"]) if side > 0 else minf(gate["from"], gate["to"]),
		gate["y"],
	)
	var shut := Vector2(-side, 0.0)
	var out := PackedVector2Array([hinge])
	for i in 9:
		out.append(hinge + shut.rotated(float(side) * SWING * i / 8.0) * LEAF)
	return out


func _within(polygon: PackedVector2Array, point: Vector2, reach: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) < reach:
			return true
	return false


func _built(district: Node2D) -> Array:
	return district.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is Checkpoint,
	)
