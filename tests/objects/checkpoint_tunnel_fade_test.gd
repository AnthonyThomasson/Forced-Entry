extends GameTest
## Ticket #344: a checkpoint's sign and neon column stand where fighters walk, so the wall fade
## (Art's `WallFade`) thins them over a character as it does tall furniture; the portal, the roof,
## its tube and its words never fade, a tunnel that did would open. Real records, all eight places.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
const STEP := 0.05
const YAWS := [0.0, 90.0, 180.0, 270.0]


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's sign and column fade over a character; its tunnel never does",
		"description": "A character under the sign's board or the column's panel thins all of it, "
			+ "and it is whole again after; under the portal, roof, tube or roof words nothing "
			+ "fades.",
		"tags": ["checkpoint", "mirror", "3d", "render", "wall-fade", "sign", "tunnel"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.set_static(WorldGenCheckpointConfig, &"count", 8)
	s.set_static(RenderConfig, &"unit", 1.0)
	s.set_static(WallFadeConfig, &"faded_amount", 0.25)


func run(t: TestContext) -> void:
	await t.frames(3)
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	var fade := WallFade.new()
	view.add_child(mirror)
	view.add_child(fade)
	fade.set_process(false)
	fade.listen(mirror)
	ObjectMeshes.register(mirror.registry)
	mirror.carry(t.world)
	var checkpoints: Array = []
	for record: Dictionary in Tunnel.records():
		checkpoints.append(await Tunnel.spawn(t, record))
	await t.frames(3)
	if not t.require(checkpoints.size() == 8, "eight checkpoints are built"):
		return
	for i in checkpoints.size():
		var name := "checkpoint %d" % i
		for part: StringName in [&"sign", &"column"]:
			_check_fades(t, fade, mirror, name, Tunnel.pieces(checkpoints[i], part))
		for part: StringName in [&"portal", &"roof", &"tube", &"words"]:
			_check_stays(t, fade, mirror, name, Tunnel.pieces(checkpoints[i], part))


## Each of `pieces` thins in all its instances while a character stands under it, at every camera
## yaw, and is whole again when they have gone.
func _check_fades(
	t: TestContext,
	fade: WallFade,
	mirror: MeshCarrier,
	name: String,
	pieces: Array,
) -> void:
	t.check(pieces.size() == 1, "%s has its sign or column" % name)
	for piece: Node2D in pieces:
		var parts := _parts(mirror, piece)
		var under := _middle(parts)
		for yaw: float in YAWS:
			_run_fade(fade, [under], yaw)
			t.check(
				parts.all(func(p: Node) -> bool: return _level(p) < 0.5),
				"%s: the %s thins over a character, yaw %d" % [name, piece.part, yaw],
			)
			_run_fade(fade, [], yaw)
			t.check(
				parts.all(func(p: Node) -> bool: return _level(p) > 0.99),
				"%s: the %s is whole again, yaw %d" % [name, piece.part, yaw],
			)


## Each of `pieces` stays whole with a character at its middle.
func _check_stays(
	t: TestContext,
	fade: WallFade,
	mirror: MeshCarrier,
	name: String,
	pieces: Array,
) -> void:
	t.check(pieces.size() == 1, "%s has its portal, roof, tube and words" % name)
	for piece: Node2D in pieces:
		var parts := _parts(mirror, piece)
		for yaw: float in YAWS:
			_run_fade(fade, [_middle(parts)], yaw)
			t.check(
				parts.all(func(p: Node) -> bool: return _level(p) > 0.99),
				"%s: the %s never fades, yaw %d" % [name, piece.part, yaw],
			)


func _run_fade(fade: WallFade, foci: Array, yaw: float) -> void:
	for i in 14:
		fade.step(STEP, yaw, PackedVector2Array(foci))


## Every geometry instance that shows `piece`.
func _parts(mirror: MeshCarrier, piece: Node2D) -> Array:
	return mirror.mesh_of(piece).find_children("*", "GeometryInstance3D", true, false)


## The plan point under the middle of `parts` together.
func _middle(parts: Array) -> Vector2:
	var box := AABB()
	for i in parts.size():
		var part := parts[i] as GeometryInstance3D
		var own: AABB = part.global_transform * part.get_aabb()
		box = own if i == 0 else box.merge(own)
	var centre := box.get_center()
	return Vector2(centre.x, centre.z)


func _level(part: Node) -> float:
	var value: Variant = (part as GeometryInstance3D).get_instance_shader_parameter(&"fade")
	return 1.0 if value == null else float(value)
