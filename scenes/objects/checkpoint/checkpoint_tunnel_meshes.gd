class_name CheckpointTunnelMeshes
## Objects domain, the meshes of a checkpoint's far end, sign and floodlights
## (`CheckpointTunnelPiece`), built from Art's mesh kit out of each piece's `shape` alone, which is
## also their cache key: checkpoints of one shape share every mesh. A lit part is a glow node of a
## `FurnitureRig`, so the Lighting domain's rhythm dims the tube with its light and nothing here
## runs per frame. The wall fade takes the sign and the neon column alone, as it takes tall
## furniture: they stand where fighters walk. A roof or a portal that faded would open the tunnel.

const Glyphs := preload("res://scenes/objects/art/glyphs.gd")
const KIND := &"checkpoint_tunnel"
## The kind of the pieces the wall fade takes, and their parts.
const BOARDS := &"checkpoint_board"
const BOARD_PARTS := [&"sign", &"column"]
## The neon column's brush strokes, on its panel: x, y from its middle, width and depth.
const STROKES := [
	Rect2(0, -24, 12, 2), Rect2(-1, -20, 2, 9), Rect2(-6, -16, 12, 2), Rect2(-5, -12, 3, 2),
	Rect2(-6, -5, 12, 2), Rect2(-4, -2, 2, 8), Rect2(2, -2, 2, 8), Rect2(-4, 2, 8, 2),
	Rect2(-6, 11, 12, 2), Rect2(-1, 11, 2, 12), Rect2(-5, 17, 3, 2), Rect2(3, 18, 3, 2),
]


## Add the pieces' kind and builder to `registry` (`MeshCarrier.registry`).
static func register(registry: MeshRegistry) -> void:
	register_kinds(registry)
	registry.builders[KIND] = Callable(CheckpointTunnelMeshes, &"build")
	registry.builders[BOARDS] = Callable(CheckpointTunnelMeshes, &"build")


## Tell `registry` what the pieces are, with no builder.
static func register_kinds(registry: MeshRegistry) -> void:
	for key: StringName in [KIND, BOARDS]:
		var kind := BodyKind.new(key, func(body: Node) -> bool: return _key_of(body) == key)
		kind.movable = false
		if key == BOARDS:
			kind.fade = FadeTraits.new()
		registry.add(kind)


## The kind `body` is of, `&""` for one that is no piece of these.
static func _key_of(body: Node) -> StringName:
	var piece := body as CheckpointTunnelPiece
	if piece == null:
		return &""
	return BOARDS if piece.part in BOARD_PARTS else KIND


## The node `piece` is shown by, in 3D units, its origin the piece's.
static func build(piece: Node2D) -> Node3D:
	var drawn := piece as CheckpointTunnelPiece
	var shape := drawn.shape
	var rig := FurnitureRig.new()
	match drawn.part:
		&"portal":
			_body(rig, _fetch("portal", shape, func() -> Mesh: return _portal(shape)))
			_shades(rig, shape)
		&"roof":
			_body(rig, _fetch("roof", shape, func() -> Mesh: return _roof(shape)))
		&"tube":
			_lit(rig, "Tube", _fetch("tube", shape, func() -> Mesh: return _tube(shape)),
					shape["color"], 0.9)
		&"words":
			_lit(rig, "Words", _fetch("words", shape, func() -> Mesh: return _words(shape)),
					shape["color"], 0.3)
		&"sign":
			_sign(rig, shape)
		&"column":
			_column(rig, shape)
		&"flood":
			_flood(rig, shape)
	return rig


## The mesh `make` builds for `shape`, one for every piece of it.
static func _fetch(id: String, shape: Dictionary, make: Callable) -> Mesh:
	return MeshCache.fetch(
		MeshCache.key("checkpoint_" + id, Vector2.ZERO, Color.WHITE, shape), make
	)


## Stand `mesh` as the unlit body of `rig`.
static func _body(rig: FurnitureRig, mesh: Mesh) -> void:
	var node := MeshNodes.instance(mesh)
	node.name = "Body"
	rig.add_child(node)


## Stand `mesh` on `rig` as a glow of `color`, named `part_name`.
static func _lit(
	rig: FurnitureRig,
	part_name: String,
	mesh: Mesh,
	color: Color,
	strength: float,
) -> void:
	rig.add_glow(mesh, color, strength).name = part_name


## A box of `footprint` from `base` px up, `height` tall, its top a shade lighter.
static func _box(kit: MeshKit, footprint: Rect2, base: float, height: float, color: Color) -> void:
	kit.box(MeshKit.volume(footprint, base, height), color, color.lightened(0.1))


## The concrete posts and beam, the hazard stripes and the rust ledge, worn.
static func _portal(shape: Dictionary) -> Mesh:
	var kit := MeshKit.new()
	var concrete: Color = shape["concrete"]
	for post: Rect2 in shape["posts"]:
		_box(kit, post, 0.0, shape["top"], concrete.darkened(0.2))
	var beam: Rect2 = shape["beam"]
	var base: float = shape["base"]
	var high: float = base + shape["beam_height"]
	_box(kit, beam, base, shape["beam_height"], concrete)
	var ledge: Vector3 = shape["ledge"]
	var roof: float = shape["roof"]
	_box(kit, Rect2(beam.position.x, beam.position.y - ledge.x, beam.size.x, ledge.x),
			roof + ledge.y, ledge.z, shape["rust"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["checkpoint_portal_wear", shape])
	_stripes(kit, shape, high, rng)
	_chips(kit, shape, high, rng)
	return kit.build()


## Hazard stripes along the beam's near edge, each worn a little off its colour.
static func _stripes(
	kit: MeshKit,
	shape: Dictionary,
	top: float,
	rng: RandomNumberGenerator,
) -> void:
	var from: float = shape["left"] + 2.0
	var to: float = shape["right"] - 2.0
	var depth: float = shape["stripe_depth"]
	var colors := [(shape["hazard"] as Color).darkened(0.15), shape["black"]]
	var x := from
	var i := 0
	while x < to - 0.5:
		var wide := minf(shape["stripe"], to - x)
		var color := ArtSurfaceConfig.jitter(rng, colors[i % 2], 0.04)
		_box(kit, Rect2(x, -depth * 0.5, wide, depth), top, 1.5, color)
		x += wide
		i += 1


## Small chips worn off the tops of the posts and the beam.
static func _chips(
	kit: MeshKit,
	shape: Dictionary,
	top: float,
	rng: RandomNumberGenerator,
) -> void:
	var beam: Rect2 = shape["beam"]
	var color := (shape["concrete"] as Color).darkened(0.35)
	for i in int(shape["chips"]):
		var post: Rect2 = shape["posts"][i % 2]
		var at := Vector2(rng.randf_range(0.0, 1.0), rng.randf_range(0.0, 1.0))
		var size := Vector2(rng.randf_range(3.0, 8.0), rng.randf_range(3.0, 6.0))
		_box(kit, Rect2(post.position + (post.size - size) * at, size), shape["top"], 0.6, color)
		var along := beam.position + (beam.size - size) * Vector2(at.y, at.x * 0.5)
		_box(kit, Rect2(along, size), top, 0.6, color)


## The dark spilling out of the mouth: three patches, each smaller and higher than the last.
static func _shades(rig: FurnitureRig, shape: Dictionary) -> void:
	var widest: float = shape["shade_radius"]
	var middle: float = (shape["left"] + shape["right"]) * 0.5
	for i in 3:
		var shade := MeshNodes.shade(widest - i * 12.0, shape["shade_strength"], 1.5 + i * 0.2)
		shade.name = "Shade%d" % i
		shade.scale = Vector3(shape["shade_width"] / (widest * 2.0), 1.0, 1.0)
		shade.position += Vector3(middle, 0.0, 6.0) * RenderConfig.unit
		rig.add_child(shade)


## The dark slab with its ribs, the open shafts behind them and a low wall along each side.
static func _roof(shape: Dictionary) -> Mesh:
	var kit := MeshKit.new()
	var slab: Rect2 = shape["slab"]
	var high: float = shape["height"]
	var top: float = high + shape["thickness"]
	var roof: Color = shape["roof"]
	_box(kit, slab, high, shape["thickness"], roof)
	var shaft: Vector2 = shape["shaft"]
	var y: float = slab.end.y - 54.0
	while y > slab.position.y + shape["rib_depth"]:
		_box(kit, Rect2(slab.position.x, y, slab.size.x, shape["rib_depth"]), top,
				shape["rib_height"], roof.lightened(0.07))
		if y - shape["shaft_gap"] > slab.position.y:
			_box(kit, Rect2(Vector2(shape["mid"] - shaft.x * 0.5, y - shape["shaft_gap"]), shaft),
					top, 6.0, shape["void"])
		y -= shape["rib_step"]
	var lip: Vector2 = shape["lip"]
	var out: float = shape["lip_out"]
	for x: float in [slab.position.x - out, slab.end.x + out - lip.x]:
		_box(kit, Rect2(x, slab.position.y, lip.x, slab.size.y), high, lip.y,
				roof.lightened(0.16))
	return kit.build()


## The tube: a slim lit bar.
static func _tube(shape: Dictionary) -> Mesh:
	var size: Vector3 = shape["tube"]
	var kit := MeshKit.new()
	kit.box(MeshKit.volume(Rect2(-size.x * 0.5, -size.y * 0.5, size.x, size.y), shape["height"],
			size.z), shape["color"])
	return kit.build()


## `text` lying flat with its top to the north, `px` px to a font pixel, centred on `at` (x and z),
## `at.y` up. A font pixel is a flat square: the sides of a raised one show on the tipped board and
## the outline pass draws them across the letters' tops.
static func _write(kit: MeshKit, text: String, px: float, at: Vector3, color: Color) -> void:
	var size := Vector2(Glyphs.text_width(text, 1), Glyphs.text_height(1)) * px
	var origin := Vector2(at.x, at.z) - size * 0.5
	for cell: Vector2 in FurnitureGlyphs.pixels(text):
		kit.box(MeshKit.volume(Rect2(origin + cell * px, Vector2(px, px)), at.y, 0.0), color)


## The roof's "EXIT" words.
static func _words(shape: Dictionary) -> Mesh:
	var kit := MeshKit.new()
	_write(kit, shape["text"], shape["px"], Vector3(0.0, shape["height"], 0.0), shape["color"])
	return kit.build()


## The posts, the board tipped toward the camera between rust strips, and its two words, lit.
static func _sign(rig: FurnitureRig, shape: Dictionary) -> void:
	_body(rig, _fetch("sign", shape, func() -> Mesh: return _sign_board(shape)))
	var px: Vector2 = shape["word_px"]
	var lines := [["DistrictWords", "DISTRICT", px.x, "cream"],
			["ExitWords", "EXIT", px.y, "sodium"]]
	var y := -(Glyphs.text_height(1) + 2) * (px.x + px.y) * 0.5
	for line: Array in lines:
		var half: float = (Glyphs.text_height(1) + 2) * line[2] * 0.5
		var color: Color = shape[line[3]]
		var middle := y + half
		var mesh := _fetch("sign_" + line[1], shape, func() -> Mesh:
			var kit := MeshKit.new()
			_tip(kit, shape)
			_write(kit, line[1], line[2], Vector3(0.0, 0.5, middle), color)
			return kit.build())
		_lit(rig, line[0], mesh, color, 1.0)
		y += half * 2.0


## Turn what `kit` builds next to lie on the sign's board: tipped toward the camera at its height.
static func _tip(kit: MeshKit, shape: Dictionary) -> void:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(shape["tilt"]))
	kit.pose(Transform3D(tilt, Vector3(0.0, shape["height"], 0.0)))


## The sign's two posts and its tipped board between two rust strips.
static func _sign_board(shape: Dictionary) -> Mesh:
	var kit := MeshKit.new()
	var post_half: float = shape["post_half"]
	for post: Array in [[post_half, "rust"], [-post_half, "steel"]]:
		var color: Color = shape[post[1]]
		kit.cylinder(Vector3(post[0], 0.0, 0.0), shape["post_radius"], shape["post_height"],
				color, color.lightened(0.15))
	_tip(kit, shape)
	var board: Vector2 = shape["board"]
	var thickness: float = shape["thickness"]
	_box(kit, Rect2(-board * 0.5, board), -thickness, thickness,
			(shape["green"] as Color).darkened(0.45))
	var lip: float = shape["lip"]
	for y: float in [-board.y * 0.5 - lip, board.y * 0.5 - 1.0]:
		_box(kit, Rect2(-board.x * 0.5 - lip, y, board.x + lip * 2.0, lip + 1.0), -1.0, 3.0,
				shape["rust"])
	return kit.build()


## The column's post, its tipped black panel and the neon strokes on it.
static func _column(rig: FurnitureRig, shape: Dictionary) -> void:
	var panel: Vector2 = shape["panel"]
	var tip := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(shape["tilt"])),
			Vector3(0.0, shape["hang"], 0.0))
	_body(rig, _fetch("column", shape, func() -> Mesh:
		var kit := MeshKit.new()
		var steel: Color = shape["steel"]
		kit.cylinder(Vector3(0.0, 0.0, -2.0), shape["post_radius"], shape["post"], steel,
				steel.lightened(0.15))
		kit.pose(tip)
		_box(kit, Rect2(-panel * 0.5, panel), -2.0, 3.0, shape["black"])
		return kit.build()))
	var cyan: Color = shape["cyan"]
	var strokes := _fetch("column_strokes", shape, func() -> Mesh:
		var kit := MeshKit.new()
		kit.pose(tip)
		for stroke: Rect2 in STROKES:
			kit.box(MeshKit.volume(stroke, 1.0, 1.0), cyan)
		return kit.build())
	_lit(rig, "Strokes", strokes, cyan, 0.9)


## A floodlight: its post, the arm reaching over, the head and the lit lens on it.
static func _flood(rig: FurnitureRig, shape: Dictionary) -> void:
	var inward: float = shape["inward"]
	var high: float = shape["post_height"]
	var arm: float = shape["arm"]
	var over := Vector2(arm * inward, 0.0)
	_body(rig, _fetch("flood", shape, func() -> Mesh:
		var kit := MeshKit.new()
		var steel: Color = shape["steel"]
		kit.cylinder(Vector3.ZERO, shape["post_radius"], high, steel.darkened(0.2))
		_box(kit, Rect2(minf(0.0, over.x), -2.0, arm, 4.0), high - 2.0, 4.0, steel)
		var head: Vector2 = shape["head"]
		_box(kit, Rect2(over - head * 0.5, head), high - 5.0, 6.0, shape["rust"])
		return kit.build()))
	var lens := _fetch("flood_lens", shape, func() -> Mesh: return _lens(shape, over))
	_lit(rig, "Lens", lens, shape["sodium"], 1.0)


## A floodlight's lit lens, over the head at `over`.
static func _lens(shape: Dictionary, over: Vector2) -> Mesh:
	var kit := MeshKit.new()
	var size: Vector2 = shape["lens"]
	kit.box(MeshKit.volume(Rect2(over - size * 0.5, size), shape["post_height"] + 1.0, 1.0),
			shape["sodium"])
	return kit.build()
