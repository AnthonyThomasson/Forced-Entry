class_name CheckpointHardware
## Objects domain, the still hardware at a checkpoint's arm, built from its record (interface 31):
## the two motor posts and the rest post between the lanes, the gate's two posts, the booth, and the
## jersey barriers and chain-link fence that close the other sidewalk, both road edges and every gap
## beside them. Everything is laid in the record's own frame and mirrored by `side`, stands off the
## driving lanes, the gate's swing and the counterweights' reach, and is solid
## (`CheckpointSolid`). `CheckpointFactory.spawn` calls `build`.

## The widest space (px) between two barriers of a row that is still a joint of one run, not an
## opening: far less than the narrowest vehicle is wide.
const WIDEST_JOINT := 16.0


## Stand the hardware of `record` under `checkpoint`, its `record`.
static func build(record: Dictionary, checkpoint: Checkpoint) -> void:
	_posts(record, checkpoint)
	var booth: Rect2 = record["booth"]
	_stand(checkpoint, "booth", CheckpointSolid.BOOTH, booth)
	_edge_barriers(record, checkpoint)
	_far_side(record, checkpoint)
	_booth_side(record, checkpoint)


## The motor posts (with their arms' lamps), the rest post and the gate's posts.
static func _posts(record: Dictionary, checkpoint: Checkpoint) -> void:
	var arm_y: float = record["arm_y"]
	var out := float(record["half"]) + CheckpointPartConfig.pivot_out
	var motor := CheckpointHardwareConfig.motor_post
	_stand(checkpoint, "motor_post_in", CheckpointSolid.MOTOR_POST,
			_about(Vector2(-out, arm_y), motor)).bear_lamp(checkpoint.arm_in)
	_stand(checkpoint, "motor_post_out", CheckpointSolid.MOTOR_POST,
			_about(Vector2(out, arm_y), motor)).bear_lamp(checkpoint.arm_out)
	var rest := _stand(checkpoint, "rest_post", CheckpointSolid.REST_POST,
			_about(Vector2(0.0, arm_y), CheckpointHardwareConfig.rest_post))
	rest.line_span = float(record["half"]) * 2.0
	var across := Vector2.ONE * CheckpointHardwareConfig.gate_post_radius * 2.0
	# the latch post stands on the booth's end of the opening, the hinge post on the wall's
	var ends := _gate_ends(record)
	var gate: Dictionary = record["gate"]
	_stand(checkpoint, "latch_post", CheckpointSolid.GATE_POST,
			_about(Vector2(ends.x, gate["y"]), across))
	_stand(checkpoint, "hinge_post", CheckpointSolid.GATE_POST,
			_about(Vector2(ends.y, gate["y"]), across))


## The gate's latch end (the booth's) and hinge end (the wall's), own x.
static func _gate_ends(record: Dictionary) -> Vector2:
	var gate: Dictionary = record["gate"]
	var low := minf(gate["from"], gate["to"])
	var high := maxf(gate["from"], gate["to"])
	return Vector2(low, high) if int(record["side"]) > 0 else Vector2(high, low)


## The barriers along both road edges, running out of the district: past the booth on its side, on
## the city's side of the arms on the other.
static func _edge_barriers(record: Dictionary, checkpoint: Checkpoint) -> void:
	var edge := (float(record["half"]) + CheckpointHardwareConfig.road_clear
			+ CheckpointHardwareConfig.barrier_width * 0.5)
	var booth_side := float(record["side"])
	for row: Array in [
		["exit", booth_side, CheckpointHardwareConfig.exit_barriers],
		["city", -booth_side, CheckpointHardwareConfig.city_barriers],
	]:
		var list: Array = row[2]
		var stood: Array[CheckpointSolid] = []
		for i in list.size():
			var at := Vector2(float(row[1]) * edge, float(record["arm_y"]) + float(list[i][0]))
			stood.append(
				_barrier(checkpoint, "%s_barrier_%d" % [row[0], i], at, PI * 0.5, list[i][1]),
			)
		_join_runs(stood)


## The other sidewalk, closed at the arms' line: barriers from the wall to where the
## counterweight swings, and the fence behind them up to the motor post.
static func _far_side(record: Dictionary, checkpoint: Checkpoint) -> void:
	var away := -float(record["side"])
	var wall := absf(record["left"] if away < 0.0 else record["right"])
	var weight := (float(record["half"]) + CheckpointPartConfig.pivot_out
			+ CheckpointHardwareConfig.weight_reach + 2.0)
	var span := wall - weight
	var gap := CheckpointHardwareConfig.barrier_gap
	var count := ceili((span + gap) / (CheckpointHardwareConfig.barrier_longest + gap))
	var stood: Array[CheckpointSolid] = []
	for i in maxi(count, 0):
		var length := (span - gap * (count - 1)) / count
		var at := Vector2(away * (weight + i * (length + gap) + length * 0.5), record["arm_y"])
		stood.append(_barrier(checkpoint, "side_barrier_%d" % i, at, 0.0, length))
	_join_runs(stood)
	_fence(checkpoint, "side_fence",
			float(record["arm_y"]) - CheckpointHardwareConfig.fence_setback,
			away * _post_edge(record), away * wall)


## The gaps on the booth's side: between the motor post and the booth, and from the gate's hinge
## post to the wall (the leaf, swung just past square, stays clear of it).
static func _booth_side(record: Dictionary, checkpoint: Checkpoint) -> void:
	var side := float(record["side"])
	var booth: Rect2 = record["booth"]
	_fence(checkpoint, "booth_fence",
			float(record["arm_y"]) - CheckpointHardwareConfig.fence_setback,
			side * _post_edge(record), booth.position.x if side > 0.0 else booth.end.x)
	var gate: Dictionary = record["gate"]
	_fence(checkpoint, "gate_fence", gate["y"],
			_gate_ends(record).y + side * CheckpointHardwareConfig.gate_post_radius,
			record["right"] if side > 0.0 else record["left"])


## How far from the middle a motor post's outer face stands, px.
static func _post_edge(record: Dictionary) -> float:
	return (float(record["half"]) + CheckpointPartConfig.pivot_out
			+ CheckpointHardwareConfig.motor_post.x * 0.5)


## A barrier `length` px long with its middle at `at`, turned `turn` from the frame.
static func _barrier(
	checkpoint: Checkpoint,
	piece_name: String,
	at: Vector2,
	turn: float,
	length: float,
) -> CheckpointSolid:
	var size := Vector2(length, CheckpointHardwareConfig.barrier_width)
	return _stand(checkpoint, piece_name, CheckpointSolid.BARRIER, _about(at, size), turn)


## Join the barriers `line`, set in order along one straight line, into runs
## (`CheckpointSolid.join`): a run ends where the next barrier is further than a joint's width, and
## that opening is left as it is.
static func _join_runs(line: Array[CheckpointSolid]) -> void:
	var held: Array[CheckpointSolid] = []
	for barrier in line:
		if not held.is_empty():
			var last := held[-1]
			var clear := (last.position.distance_to(barrier.position)
					- (last.size.x + barrier.size.x) * 0.5)
			if clear > WIDEST_JOINT:
				CheckpointSolid.join(held)
				held = []
		held.append(barrier)
	if not held.is_empty():
		CheckpointSolid.join(held)


## A run of fence along own x from `from`, on its side of the middle, out to `to` at `y`; nothing
## for a run too short to matter, or one whose end is already behind its start.
static func _fence(
	checkpoint: Checkpoint,
	piece_name: String,
	y: float,
	from: float,
	to: float,
) -> void:
	var length := (to - from) * signf(from)
	if length < CheckpointHardwareConfig.fence_shortest:
		return
	var size := Vector2(length, CheckpointHardwareConfig.fence_depth)
	_stand(checkpoint, piece_name, CheckpointSolid.FENCE,
			_about(Vector2((from + to) * 0.5, y), size))


## The rect of `size` about `middle`.
static func _about(middle: Vector2, size: Vector2) -> Rect2:
	return Rect2(middle - size * 0.5, size)


## A piece of `kind` named `piece_name` over `footprint` (own frame, before it is turned `turn`
## about its middle).
static func _stand(
	checkpoint: Checkpoint,
	piece_name: String,
	kind: StringName,
	footprint: Rect2,
	turn := 0.0,
) -> CheckpointSolid:
	var record := checkpoint.record
	var solid := CheckpointSolid.new()
	solid.name = piece_name
	solid.kind = kind
	solid.size = footprint.size
	solid.side = record["side"]
	# wear from a stream of its own: the same place and piece is always worn the same way
	solid.variant = posmod(
		hash(["checkpoint_wear", record.get("place", 0), piece_name]),
		maxi(CheckpointMeshConfig.wears, 1),
	)
	checkpoint.add_child(solid)
	var frame: Transform2D = record["frame"]
	solid.global_transform = frame * Transform2D(turn, footprint.get_center())
	return solid
