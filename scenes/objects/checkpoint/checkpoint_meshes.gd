class_name CheckpointMeshes
extends RefCounted
## Objects domain, the 3D meshes of a checkpoint's arm hardware (interface 27): what the 3D view is
## told of its bodies and the builders of the two booms and the gate leaf (the still pieces:
## `checkpoint_still_meshes.gd`). Each mesh is built in its body's own frame and carried on its
## twin, so a boom lifts and a leaf swings as their parts pose them, with no script of their own.
## Meshes of one size are shared by every checkpoint (`MeshCache`). The unseen line is claimed and
## has none.

const Still := preload("res://scenes/objects/checkpoint/checkpoint_still_meshes.gd")
## The keys of the kinds: an arm or the gate, a still piece, the unseen line.
const PART := &"checkpoint_part"
const STILL := &"checkpoint_still"
const LINE := &"checkpoint_line"
## Where a boom's counterweight starts behind its pivot (px along the boom; it ends at
## `CheckpointHardwareConfig.weight_reach`), and its rust collar, `[from, to]` px.
const WEIGHT_NEAR := -6.0
const COLLAR := [5.0, 11.0]
## A boom's half thickness across and up, px.
const BOOM := Vector2(3.5, 3.0)
## The leaf stops this far (px) short of its latch post's middle, its bars this far apart, and the
## stripes of its cap rail this long.
const LATCH_GAP := 7.0
const BAR_GAP := 7.0
const CAP_STRIPE := 9.0


## Add the kinds and builders of a checkpoint's bodies to `registry`.
static func register(registry: MeshRegistry) -> void:
	register_kinds(registry)
	registry.builders[PART] = _part
	registry.builders[STILL] = Still.build


## Tell `registry` what an arm or the gate, a still piece and the unseen line are, with no builder.
static func register_kinds(registry: MeshRegistry) -> void:
	var part := BodyKind.new(PART, func(body: Node) -> bool:
		return body is CheckpointArm or body is CheckpointGate)
	registry.add(part)
	var still := BodyKind.new(STILL, func(body: Node) -> bool: return body is CheckpointSolid)
	still.movable = false
	registry.add(still)
	var line := BodyKind.new(LINE, func(body: Node) -> bool: return body is CheckpointLine)
	line.movable = false
	registry.add(line)


## The boom of an arm, or the leaf of the gate.
static func _part(body: Node2D) -> Node3D:
	var arm := body is CheckpointArm
	var length: float = body.get("length")
	var key := MeshCache.key("checkpoint_arm" if arm else "checkpoint_gate",
			Vector2(length, 0.0), Color.WHITE, _tuning())
	var mesh := MeshCache.fetch(key, func() -> Mesh:
		return _boom(length) if arm else _leaf(length))
	return MeshNodes.instance(mesh)


## Every tuned value a part's shape reads.
static func _tuning() -> Dictionary:
	return {
		"arm": CheckpointPartConfig.arm_height,
		"stripe": CheckpointMeshConfig.stripe_length,
		"weight": CheckpointHardwareConfig.weight_reach,
		"gate": [CheckpointPartConfig.gate_base, CheckpointPartConfig.gate_top],
		"colours": [CheckpointArtConfig.red, CheckpointArtConfig.white, CheckpointArtConfig.steel,
				CheckpointArtConfig.rust, CheckpointArtConfig.hazard, CheckpointArtConfig.black],
	}


## A red and white boom from its pivot (x 0) `length` px out, its counterweight behind it.
static func _boom(length: float) -> Mesh:
	var high := CheckpointPartConfig.arm_height
	var kit := MeshKit.new()
	_stripes(kit, Rect2(0.0, -BOOM.x, length, BOOM.x * 2.0), Vector2(high - BOOM.y, BOOM.y * 2.0),
			[
				CheckpointArtConfig.red,
				CheckpointArtConfig.white,
			], CheckpointMeshConfig.stripe_length)
	var far := -CheckpointHardwareConfig.weight_reach
	kit.box(MeshKit.volume(Rect2(far, -7.0, WEIGHT_NEAR - far, 14.0), high - 7.0, 14.0),
			CheckpointArtConfig.steel.darkened(0.2))
	kit.box(MeshKit.volume(Rect2(COLLAR[0], -5.0, COLLAR[1] - COLLAR[0], 10.0), high - 5.0, 10.0),
			CheckpointArtConfig.rust)
	return kit.build()


## The steel mesh leaf of the gate from its hinge (x 0): two rails, upright bars and a striped cap.
static func _leaf(length: float) -> Mesh:
	var wide := length - LATCH_GAP
	var base := CheckpointPartConfig.gate_base
	var top := CheckpointPartConfig.gate_top
	var kit := MeshKit.new()
	for at: float in [base + 6.0, top - 6.0]:
		kit.box(MeshKit.volume(Rect2(0.0, -2.5, wide, 5.0), at, 4.0), CheckpointArtConfig.steel)
	var x := 0.0
	while x <= wide:
		var bar := Rect2(x - 3.0 if x > 0.0 else 0.0, -1.5, 3.0, 3.0)
		kit.box(MeshKit.volume(bar, base, top - base), CheckpointArtConfig.steel.lightened(0.2))
		x += BAR_GAP
	_stripes(kit, Rect2(0.0, -4.5, wide, 9.0), Vector2(top - 2.0, 3.0),
			[CheckpointArtConfig.hazard, CheckpointArtConfig.black], CAP_STRIPE)
	return kit.build()


## Boxes of two colours in turn, `step` px long, filling `over` along x, `span` `(base, height)`.
static func _stripes(kit: MeshKit, over: Rect2, span: Vector2, colours: Array, step: float) -> void:
	var x := over.position.x
	var i := 0
	while x < over.end.x - 0.5:
		var long := minf(step, over.end.x - x)
		kit.box(MeshKit.volume(Rect2(x, over.position.y, long, over.size.y), span.x, span.y),
				colours[i % 2])
		x += long
		i += 1
