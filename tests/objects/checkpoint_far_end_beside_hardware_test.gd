extends GameTest
## Ticket #344: a checkpoint's far end, sign and floodlights and its hardware at the arm are built
## apart, so they are checked together: seen from above, nothing of the first lies over a barrier,
## a fence, the booth, a post, an arm or the gate. Real records, all eight places of several seeds.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
const SEEDS := [1, 2, 3, 5, 8]
## How far (px) two footprints may lie over each other before it counts.
const TOUCH := 0.05


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's sign, floodlights and tunnel lie over none of its hardware",
		"description": "On all eight places of five seeds no mesh of the portal, roof, tube, "
			+ "words, sign, column or floodlights lies over a mesh of the barriers, fences, "
			+ "booth, posts, arms or gate, seen from above.",
		"tags": ["checkpoint", "objects", "mirror", "3d", "sign", "floodlight"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.set_static(WorldGenCheckpointConfig, &"count", 8)
	s.set_static(RenderConfig, &"unit", 1.0)


func run(t: TestContext) -> void:
	await t.frames(3)
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	ObjectMeshes.register(mirror.registry)
	mirror.carry(t.world)
	for district_seed: int in SEEDS:
		for record: Dictionary in Tunnel.records(district_seed):
			var name := "seed %d place %d" % [district_seed, record["place"]]
			var checkpoint := await Tunnel.spawn(t, record)
			_check_apart(t, name, mirror, checkpoint)
			checkpoint.queue_free()
			await t.frames(2)


## No footprint of the far end's, the sign's or the floodlights' meshes lies over the hardware's.
func _check_apart(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	checkpoint: Checkpoint,
) -> void:
	var ours := {}
	var theirs := {}
	for piece in checkpoint.get_children():
		var shown := mirror.mesh_of(piece)
		if shown == null:
			continue
		var into: Dictionary = ours if piece is CheckpointTunnelPiece else theirs
		into[String(piece.name)] = _footprints(shown)
	var named := ["arm_in", "arm_out", "gate", "booth", "side_fence", "city_barrier_0"]
	var shown_of := func(piece: String) -> bool: return theirs.has(piece)
	if not t.require(ours.size() >= 8 and named.all(shown_of),
			"%s: both jobs' pieces are shown (%d, %s)" % [name, ours.size(), theirs.keys()]):
		return
	var over: Array = []
	for mine: String in ours:
		for other: String in theirs:
			if _meet(ours[mine], theirs[other]):
				over.append("%s over %s" % [mine, other])
	t.check(over.is_empty(), "%s: nothing lies over the hardware (%s)" % [name, over])


## The plan rect of each mesh that shows `shown`, itself included.
func _footprints(shown: Node3D) -> Array:
	var parts := shown.find_children("*", "MeshInstance3D", true, false)
	if shown is MeshInstance3D:
		parts.append(shown)
	var out: Array = []
	for part: MeshInstance3D in parts:
		if part.mesh == null:
			continue
		var box := part.global_transform * part.get_aabb()
		out.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	return out


func _meet(a: Array, b: Array) -> bool:
	return a.any(
		func(one: Rect2) -> bool:
			return b.any(
				func(two: Rect2) -> bool: return one.grow(-TOUCH).intersects(two)
			)
	)
