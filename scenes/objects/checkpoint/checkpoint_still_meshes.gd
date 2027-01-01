extends RefCounted
## Objects domain, the 3D meshes of a checkpoint's still pieces (`CheckpointSolid`), each in the
## piece's own frame: the motor posts and their arm's signal lamp (`checkpoint_lamp.gd`), the rest
## post and the stop line, the gate's posts, the booth, jersey barriers and chain-link fence, in the
## picked look's shapes and colours (`CheckpointArtConfig`, `CheckpointMeshConfig`). Pieces alike
## share one mesh.

const Lamp := preload("res://scenes/objects/checkpoint/checkpoint_lamp.gd")
## A jersey barrier's profile, `(across, up)` px at the width and height of the look's (20 x 23):
## its wide foot and its narrow stem, which meet at the knee (its collider's step too,
## `CheckpointSolid`).
const KNEE := 10
const FOOT := [[-10, 0], [10, 0], [10, 4], [5, KNEE], [-5, KNEE], [-10, 4]]
const STEM := [[-5, KNEE], [5, KNEE], [3.5, 23], [-3.5, 23]]
const PROFILE := Vector2(20.0, 23.0)
## A fence post's radius and flat faces, its rails' heights and how far each crossed wire leans.
const POST_RADIUS := 2.0
const POST_SIDES := 6
const RAILS := [30.0, 44.0, 54.0]
const WIRE_LEAN := 0.7


## The node a still piece is shown by.
static func build(body: Node2D) -> Node3D:
	var solid := body as CheckpointSolid
	var mesh := MeshCache.fetch(_key(solid), func() -> Mesh: return _mesh(solid))
	var node := MeshNodes.instance(mesh)
	if solid.kind == CheckpointSolid.BOOTH:
		node.add_child(_windows(solid))
	elif solid.kind == CheckpointSolid.MOTOR_POST and solid.arm != null:
		node.add_child(Lamp.build(solid))
	return node


## What a piece's mesh is made from.
static func _key(solid: CheckpointSolid) -> String:
	return MeshCache.key("checkpoint_" + solid.kind, solid.size, Color.WHITE, {
		"variant": solid.variant if solid.kind == CheckpointSolid.BARRIER else 0,
		"side": solid.side if solid.kind == CheckpointSolid.BOOTH else 0,
		"line": solid.line_span,
		"heights": [CheckpointMeshConfig.motor_post_height, CheckpointMeshConfig.rest_post_height,
				CheckpointMeshConfig.gate_post_height, CheckpointMeshConfig.booth_walls,
				CheckpointMeshConfig.roof_base, CheckpointMeshConfig.roof_top,
				CheckpointHardwareConfig.barrier_height, CheckpointHardwareConfig.fence_height,
				CheckpointMeshConfig.fence_post_gap, ObjectStreetMeshConfig.kerb],
		"colours": [CheckpointArtConfig.concrete, CheckpointArtConfig.steel,
				CheckpointArtConfig.rust, CheckpointArtConfig.paint, CheckpointArtConfig.hazard,
				CheckpointArtConfig.black, CheckpointArtConfig.stop_line, CheckpointArtConfig.pipe],
	})


## The mesh of `solid`'s kind.
static func _mesh(solid: CheckpointSolid) -> Mesh:
	var kit := MeshKit.new()
	match solid.kind:
		CheckpointSolid.MOTOR_POST:
			_motor_post(kit, solid.size)
		CheckpointSolid.REST_POST:
			_rest_post(kit, solid.size, solid.line_span)
		CheckpointSolid.GATE_POST:
			_gate_post(kit, solid.size.x * 0.5)
		CheckpointSolid.BOOTH:
			_booth(kit, solid.size, solid.side)
		CheckpointSolid.BARRIER:
			_barrier(kit, solid.size, solid.variant)
		CheckpointSolid.FENCE:
			_fence(kit, solid.size.x)
	return kit.build()


## A box over a footprint `across` px, centred on the piece, its top a shade lighter.
static func _block(
	kit: MeshKit,
	across: Vector2,
	base: float,
	height: float,
	colour: Color,
) -> void:
	kit.box(MeshKit.volume(Rect2(-across * 0.5, across), base, height), colour,
			colour.lightened(0.1))


## A hazard yellow post on a rust foot.
static func _motor_post(kit: MeshKit, size: Vector2) -> void:
	_block(kit, size - Vector2(2.0, 2.0), 0.0, CheckpointMeshConfig.motor_post_height,
			CheckpointArtConfig.hazard)
	_block(kit, size, 0.0, 8.0, CheckpointArtConfig.rust)


## The post the booms' tips rest on, between the lanes, and the stop line painted across them.
static func _rest_post(kit: MeshKit, size: Vector2, line_span: float) -> void:
	var cap := CheckpointMeshConfig.rest_post_height - 2.0
	_block(kit, size, 0.0, cap, CheckpointArtConfig.steel)
	_block(kit, size + Vector2(4.0, 4.0), cap, 2.0, CheckpointArtConfig.rust)
	# the paint lies on the road, a kerb below the post's own ground
	kit.box(MeshKit.volume(Rect2(-line_span * 0.5, 14.0, line_span, 5.0),
			-ObjectStreetMeshConfig.kerb, 0.6), CheckpointArtConfig.stop_line)


## A rust post with a hazard ring at its foot.
static func _gate_post(kit: MeshKit, radius: float) -> void:
	var rust := CheckpointArtConfig.rust
	kit.cylinder(Vector3.ZERO, radius, CheckpointMeshConfig.gate_post_height, rust,
			rust.lightened(0.15))
	kit.cylinder(Vector3.ZERO, radius + 1.5, 6.0, CheckpointArtConfig.hazard)


## The booth, but its lit windows: painted walls on a dark skirt under a ribbed tin roof with a
## skylight frame, a vent and a pipe. `side` 1 faces the road toward -x.
static func _booth(kit: MeshKit, size: Vector2, side: int) -> void:
	var half := size * 0.5
	var steel := CheckpointArtConfig.steel
	_block(kit, size, 0.0, CheckpointMeshConfig.booth_walls, CheckpointArtConfig.paint)
	_block(kit, size + Vector2(2.0, 2.0), 0.0, 10.0, CheckpointArtConfig.rust.darkened(0.2))
	var roof := Rect2(-half, size).grow(6.0)
	var base := CheckpointMeshConfig.roof_base
	var x := roof.position.x
	var i := 0
	while x < roof.end.x:
		var rib := Rect2(x, roof.position.y, minf(6.0, roof.end.x - x), roof.size.y)
		var colour := steel.darkened(0.1 * (i % 2))
		kit.box(MeshKit.volume(rib, base, 4.0 + (i % 2) * 2.5), colour, colour.lightened(0.1))
		x += 6.0
		i += 1
	var black := CheckpointArtConfig.black
	kit.box(MeshKit.volume(_in_booth(size, side, Rect2(7, 43, 32, 26)), base + 3.0, 4.0), black)
	kit.box(MeshKit.volume(_in_booth(size, side, Rect2(22, 46, 2, 20)), base + 8.0, 0.5), black)
	kit.box(MeshKit.volume(_in_booth(size, side, Rect2(12, 7, 22, 18)), base + 5.0, 9.0),
			steel.lightened(0.15))
	var pipe := _in_booth(size, side, Rect2(16, 9, 14, 14)).get_center()
	kit.cylinder(Vector3(pipe.x, 0.0, pipe.y), 7.0, base + 15.5, CheckpointArtConfig.pipe,
			CheckpointArtConfig.pipe.lightened(0.15))


## The booth's lit windows, on the road's face and the city's, and its skylight: glowing.
static func _windows(solid: CheckpointSolid) -> MeshInstance3D:
	var size := solid.size
	var side := solid.side
	var colour := CheckpointArtConfig.window
	var key := MeshCache.key("checkpoint_windows", size, colour, {
		"side": side, "roof": CheckpointMeshConfig.roof_base,
	})
	var mesh := MeshCache.fetch(key, func() -> Mesh:
		var kit := MeshKit.new()
		kit.box(MeshKit.volume(_in_booth(size, side, Rect2(-1, 15, 2, 44)), 28.0, 20.0), colour)
		kit.box(MeshKit.volume(_in_booth(size, side, Rect2(8, size.y - 1.0, 30, 2)), 28.0, 20.0),
				colour)
		kit.box(MeshKit.volume(_in_booth(size, side, Rect2(10, 46, 26, 20)),
				CheckpointMeshConfig.roof_base + 7.0, 1.0), colour)
		return kit.build())
	var node := MeshNodes.instance(mesh, Color.WHITE, false)
	MeshNodes.glow(node, colour, CheckpointMeshConfig.window_glow)
	return node


## `spot`, measured from the booth's north-west corner with the road to its west, about the booth's
## middle: mirrored when the road is to the east (`side` -1).
static func _in_booth(size: Vector2, side: int, spot: Rect2) -> Rect2:
	var out := Rect2(spot.position - size * 0.5, spot.size)
	if side < 0:
		out.position.x = -out.end.x
	return out


## A jersey barrier along x, stained a shade by its `variant`, a chip of hazard paint on top.
static func _barrier(kit: MeshKit, size: Vector2, variant: int) -> void:
	var tone := 0.06 * variant
	var concrete := CheckpointArtConfig.concrete.darkened(tone)
	var scale := Vector2(CheckpointHardwareConfig.barrier_width,
			CheckpointHardwareConfig.barrier_height) / PROFILE
	var path := PackedVector3Array([Vector3(-size.x * 0.5, 0, 0), Vector3(size.x * 0.5, 0, 0)])
	for part: Array in [[FOOT, concrete.darkened(0.12)], [STEM, concrete]]:
		var profile := PackedVector2Array()
		for point: Array in part[0]:
			profile.append(Vector2(point[0], point[1]) * scale)
		kit.loft(path, profile, part[1])
	kit.box(MeshKit.volume(Rect2(-4, -4, 8, 8), CheckpointHardwareConfig.barrier_height, 0.6),
			CheckpointArtConfig.hazard.darkened(0.25 + tone))


## A run of chain-link `length` px along x: posts, three rails and crossed wire.
static func _fence(kit: MeshKit, length: float) -> void:
	var steel := CheckpointArtConfig.steel
	var high := CheckpointHardwareConfig.fence_height
	var half := length * 0.5
	var gap := CheckpointMeshConfig.fence_post_gap
	var bays := maxi(roundi(length / gap), 1)
	kit.sides = POST_SIDES
	for i in bays + 1:
		kit.cylinder(Vector3(-half + length * i / bays, 0, 0), POST_RADIUS, high, steel)
	for at: float in RAILS:
		kit.box(MeshKit.volume(Rect2(-half, -1.0, length, 2.0), at, 2.0), steel)
	var bay := length / bays
	for i in bays:
		for lean: float in [WIRE_LEAN, -WIRE_LEAN]:
			var middle := Vector3(-half + bay * (i + 0.5), high - 1.0, 0.0)
			kit.pose(Transform3D(Basis(Vector3.UP, lean), middle))
			kit.box(MeshKit.volume(Rect2(-bay * 0.5, -0.6, bay, 1.2), 0.0, 1.0),
					steel.lightened(0.25))
	kit.pose(Transform3D.IDENTITY)
