extends GameTest
## Security checkpoints (#344), standing in a built district: one for each record, its arms, gate
## and unseen line at the record's places, on all four sides, its arms over the driving lanes and
## working for a civilian, all freed with the district; none with a count of 0 or the switch off.
## Read through `DistrictReads.get_checkpoints` and the built `Checkpoint` nodes.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 1
## The brief's default count, and how far a boom's tip stops short of the road's middle (px).
const DEFAULT_COUNT := 3
const MIDDLE_GAP := 4.0
const PARKED := Vector2(-600, -600)


func describe() -> Dictionary:
	return {
		"name": "A district stands a working checkpoint at each of its records",
		"description": "Three by default, one at each record, on all four sides at eight; arms "
			+ "over the driving lanes and open for a civilian; freed with the district, none at "
			+ "a count of 0 or with checkpoints off.",
		"tags": ["worldgen", "district", "checkpoint", "arm", "gate"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"driver", &"puppet", PARKED + Vector2(300, 0), civilian)
	s.vehicle(&"car", &"car", PARKED)


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	await _default_count(t, car)
	StaticLedger.override(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	await _all_places(t, car)
	StaticLedger.override(WorldGenCheckpointConfig, &"count", 0)
	await _none(t, "count 0")
	StaticLedger.override(WorldGenCheckpointConfig, &"count", DEFAULT_COUNT)
	StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
	await _none(t, "switched off")


func _default_count(t: TestContext, car: Node) -> void:
	var district := await _build(t)
	var built := _built(district)
	t.expect_eq(built.size(), DEFAULT_COUNT, "three checkpoints by default")
	await _check_all(t, district, car)
	var nodes: Array = []
	for checkpoint: Checkpoint in built:
		var parts := [checkpoint.arm_in, checkpoint.arm_out, checkpoint.gate, checkpoint.line]
		nodes.append_array(parts)
	district.queue_free()
	await t.frames(2)
	t.check(
		nodes.all(func(node: Variant) -> bool: return not is_instance_valid(node)),
		"they are freed with the district",
	)


func _all_places(t: TestContext, car: Node) -> void:
	var district := await _build(t)
	var built := _built(district)
	t.expect_eq(built.size(), Checkpoints.PLACES, "one at each of the eight places")
	var sides := Checkpoints.distinct(built.map(
		func(c: Checkpoint) -> Vector2: return c.record["outward"],
	))
	t.expect_eq(sides.size(), 4, "on all four sides of the district")
	await _check_all(t, district, car)
	district.queue_free()
	await t.frames(2)


func _none(t: TestContext, why: String) -> void:
	var district := await _build(t)
	t.expect_eq(_built(district).size(), 0, "%s: no checkpoint is built" % why)
	district.queue_free()
	await t.frames(2)


func _build(t: TestContext) -> Node2D:
	var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
	await t.frames(3)
	return district


func _built(district: Node2D) -> Array:
	return district.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is Checkpoint,
	)


## Each record has its checkpoint: its parts twinned, its line across the whole opening, its arms
## over the driving lanes, and working.
func _check_all(t: TestContext, district: Node2D, car: Node) -> void:
	var records := DistrictReads.get_checkpoints(district)
	var built := _built(district)
	for record: Dictionary in records:
		var at := "place %d" % record["place"]
		var found := built.filter(
			func(c: Checkpoint) -> bool: return c.record["place"] == record["place"],
		)
		if not t.check(found.size() == 1, "%s: %d checkpoints" % [at, found.size()]):
			continue
		var checkpoint: Checkpoint = found[0]
		var parts: Array = [checkpoint.arm_in, checkpoint.arm_out, checkpoint.gate]
		for node: Node2D in parts + [checkpoint.line]:
			t.check(TwinSpace.twin_for(node) != null, "%s: %s has its twin" % [at, node.name])
		_check_line(t, at, record, checkpoint.line)
		_check_booms(t, at, record, checkpoint)
		for part: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
			t.check(part.request_open(car), "%s: %s opens for a civilian's car" % [at, part.name])
	await t.seconds(1.2)
	for checkpoint: Checkpoint in built:
		t.check(checkpoint.arm_in.is_open() and checkpoint.arm_out.is_open(), "the arms are up")


func _check_line(t: TestContext, at: String, record: Dictionary, line: CheckpointLine) -> void:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var own := _bounds(back * line.slab())
	t.expect_near(own.position.x, record["left"], 0.1, "%s: the line from wall" % at)
	t.expect_near(own.end.x, record["right"], 0.1, "%s: the line to wall" % at)
	t.expect_near(own.get_center().y, record["line_y"], 0.1, "%s: the line's depth" % at)


## Both booms, shut, lie at the arm's depth and between them cover the driving lanes but for the
## gap at the middle.
func _check_booms(
	t: TestContext,
	at: String,
	record: Dictionary,
	checkpoint: Checkpoint,
) -> void:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var half: float = record["half"]
	for pair: Array in [[checkpoint.arm_in, -1.0], [checkpoint.arm_out, 1.0]]:
		var arm: CheckpointArm = pair[0]
		var side: float = pair[1]
		var holder := TwinSpace.twin_for(arm).get_child(0) as CollisionShape3D
		var own := _bounds(back * TwinShapes.footprint_of(holder.shape, holder.global_transform))
		var inner := own.position.x if side > 0.0 else own.end.x
		var outer := own.end.x if side > 0.0 else own.position.x
		t.expect_near(inner, side * MIDDLE_GAP, 0.1, "%s: %s's tip" % [at, arm.name])
		t.check(absf(outer) >= half, "%s: %s spans its lane (%.1f)" % [at, arm.name, outer])
		t.expect_near(own.get_center().y, record["arm_y"], 0.1, "%s: %s's depth" % [at, arm.name])


func _bounds(points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds
