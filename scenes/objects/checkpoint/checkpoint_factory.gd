class_name CheckpointFactory
## Objects domain (interface 31): builds a checkpoint's moving parts, unseen line, still hardware at
## the arm (`CheckpointHardware`) and still far end (`CheckpointTunnel`) from its record. The record
## is World Generation's (`DistrictReads.get_checkpoints`): `frame` maps the checkpoint's own frame
## to the world (origin on the outer street's edge at the middle of the driving lanes, -y out of the
## district, x to the right looking out, quarter turns only, never mirrored), and everything else is
## in that frame, px: `half` (half the driving width), `left` / `right` (the opening's wall faces),
## `side` (-1 or 1: the side the booth and gate are on), `arm_y`, `line_y`, `mouth_y` and `end_y`
## (the tunnel's mouth and back) and `gate` (`{ from, to, y }`, its opening along x). `link.path`
## (world) is the walkers' way the sign keeps off.


## The checkpoint of `record`, under `parent`, its arms and gate shut, its still hardware
## (`CheckpointHardware`) and far end (`CheckpointTunnel`) standing.
static func spawn(record: Dictionary, parent: Node) -> Checkpoint:
	var checkpoint := Checkpoint.new()
	checkpoint.name = "Checkpoint %d" % int(record.get("place", 0))
	checkpoint.record = record
	parent.add_child(checkpoint)
	var frame: Transform2D = record["frame"]
	var half: float = record["half"]
	var arm_y: float = record["arm_y"]
	var post := half + CheckpointPartConfig.pivot_out
	checkpoint.arm_out = _arm(checkpoint, "arm_out", frame, Vector2(post, arm_y), PI)
	checkpoint.arm_in = _arm(checkpoint, "arm_in", frame, Vector2(-post, arm_y), 0.0)
	checkpoint.gate = _gate(checkpoint, record, frame)
	checkpoint.line = _line(checkpoint, record, frame)
	CheckpointHardware.build(record, checkpoint)
	CheckpointTunnel.build(record, checkpoint)
	return checkpoint


## An arm named `part_name` pivoting at `pivot` (own frame), its boom lying `turned` radians from
## the frame's x when shut.
static func _arm(
	checkpoint: Checkpoint,
	part_name: String,
	frame: Transform2D,
	pivot: Vector2,
	turned: float,
) -> CheckpointArm:
	var arm := CheckpointArm.new()
	arm.name = part_name
	arm.length = absf(pivot.x) - CheckpointPartConfig.tip_gap
	_place(checkpoint, arm, frame, pivot, turned)
	return arm


## The gate across `record`'s opening, hinged at its end nearest the wall on the booth's side.
static func _gate(
	checkpoint: Checkpoint,
	record: Dictionary,
	frame: Transform2D,
) -> CheckpointGate:
	var across: Dictionary = record["gate"]
	var side: int = record["side"]
	var low := minf(across["from"], across["to"])
	var high := maxf(across["from"], across["to"])
	var gate := CheckpointGate.new()
	gate.name = "gate"
	gate.length = high - low
	# the shut leaf runs from the hinge toward the road, -x on the booth's side 1; turning it a
	# quarter the way `side` says carries it to -y, out of the district
	gate.turn = float(side)
	var hinge := Vector2(high if side > 0 else low, across["y"])
	_place(checkpoint, gate, frame, hinge, PI if side > 0 else 0.0)
	return gate


## The unseen line across `record`'s whole opening at `line_y`.
static func _line(
	checkpoint: Checkpoint,
	record: Dictionary,
	frame: Transform2D,
) -> CheckpointLine:
	var left: float = record["left"]
	var right: float = record["right"]
	var line := CheckpointLine.new()
	line.name = "unseen_line"
	line.half_width = (right - left) * 0.5
	line.depth = float(record["line_y"]) - float(record["end_y"])
	_place(checkpoint, line, frame, Vector2((left + right) * 0.5, record["line_y"]), 0.0)
	return line


## Stand `part` under `checkpoint` at `at` (own frame) turned `turned` radians from the frame.
static func _place(
	checkpoint: Checkpoint,
	part: Node2D,
	frame: Transform2D,
	at: Vector2,
	turned: float,
) -> void:
	checkpoint.add_child(part)
	part.global_transform = frame * Transform2D(turned, at)
