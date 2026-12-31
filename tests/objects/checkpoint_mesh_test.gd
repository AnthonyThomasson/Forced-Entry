extends GameTest
## Ticket #344: the hardware at a checkpoint's arm as it is shown. Every piece has a mesh and the
## unseen line none; the two booms are red and white with a counterweight and swing up as their
## arms open; the steel mesh gate leaf swings out with the gate; checkpoints share their meshes.
## Sizes and colours are the picked look's (the arms 39 px up, the tips resting 4 px short of the
## road's middle, the booth 58 px of walls under a tin roof), written here by hand.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const ArtKinds := preload("res://tests/_art/art_kinds.gd")
const RED := Color(0.72, 0.13, 0.09)
const WHITE := Color(0.8, 0.77, 0.68)
const LAMP_RED := Color(1.0, 0.16, 0.1)
const LAMP_GREEN := Color(0.25, 1.0, 0.4)
const ARM_HEIGHT := 39.0
const TIP_GAP := 4.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's arm hardware is shown, and moves as its arms and gate do",
		"description": "Red and white booms that lift, a gate leaf that swings, posts, booth, "
			+ "barriers and fence, each with a mesh shared between checkpoints; no mesh for the "
			+ "unseen line.",
		"tags": ["checkpoint", "objects", "mirror", "3d", "meshkit", "arm", "gate"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(-75, 300), PI * 0.5)
	s.actor(&"driver", &"puppet", Maps.at(-75, 600), { "faction": Factions.CIVILIAN })
	s.actor(&"walker", &"puppet", Maps.at(236, 0), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	var first := await Maps.spawn(t)
	var second := await Maps.spawn(t)
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	ObjectMeshes.register(mirror.registry)
	mirror.carry(t.world)
	await t.frames(3)
	var solids := first.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is CheckpointSolid,
	)
	for node: Node2D in solids + [first.arm_in, first.arm_out, first.gate]:
		if not t.require(not _meshes(mirror, node).is_empty(), "%s is shown" % node.name):
			return
	t.expect_eq(_meshes(mirror, first.line).size(), 0, "the unseen line is not shown")
	_check_named(t, first, solids)
	_check_shared(t, mirror, first, second)
	_check_heights(t, mirror, first)
	_check_shut(t, mirror, first)
	_check_knobs(t, mirror, first, LAMP_RED, "arm down")
	for arm: CheckpointPart in [first.arm_in, first.arm_out]:
		t.check(arm.request_open(car), "%s opens" % arm.name)
	t.check(first.gate.request_open(t.actor(&"walker")), "the gate opens")
	await t.seconds(1.2)
	_check_open(t, mirror, first)
	_check_knobs(t, mirror, first, LAMP_GREEN, "arm up")


## Each body is of a named kind, with the builders set aside too (`ArtKinds`).
func _check_named(t: TestContext, checkpoint: Checkpoint, solids: Array) -> void:
	for node: Node in [checkpoint.arm_in, checkpoint.arm_out, checkpoint.gate]:
		t.expect_eq(ArtKinds.kind_of(node), CheckpointMeshes.PART, "%s's kind" % node.name)
	for node: Node in solids:
		t.expect_eq(ArtKinds.kind_of(node), CheckpointMeshes.STILL, "%s's kind" % node.name)
	t.expect_eq(ArtKinds.kind_of(checkpoint.line), CheckpointMeshes.LINE, "the line's kind")


## The knob behind each motor post, the one part of it that glows, shows `colour`.
func _check_knobs(
	t: TestContext,
	mirror: MeshCarrier,
	checkpoint: Checkpoint,
	colour: Color,
	when: String,
) -> void:
	for post: String in ["motor_post_in", "motor_post_out"]:
		var knobs := _meshes(mirror, checkpoint.get_node(post)).filter(
			func(node: MeshInstance3D) -> bool:
				return node.get_instance_shader_parameter(&"emissive") != null,
		)
		if not t.check(knobs.size() == 1, "%s: %s has one glowing knob" % [when, post]):
			continue
		for parameter: StringName in [&"base_color", &"emissive"]:
			var shown: Color = knobs[0].get_instance_shader_parameter(parameter)
			t.check(shown.is_equal_approx(colour),
				"%s: %s's knob %s is %s, not %s" % [when, post, parameter, shown, colour])


## Two checkpoints show their like pieces by the same meshes.
func _check_shared(
	t: TestContext,
	mirror: MeshCarrier,
	first: Checkpoint,
	second: Checkpoint,
) -> void:
	for piece: String in ["arm_in", "arm_out", "gate", "booth", "motor_post_in", "rest_post",
			"latch_post", "side_fence", "exit_barrier_0"]:
		var one := _meshes(mirror, first.get_node(piece))
		var other := _meshes(mirror, second.get_node(piece))
		if t.check(one.size() > 0 and other.size() == one.size(), "%s is shown twice" % piece):
			for i in one.size():
				t.check(one[i].mesh == other[i].mesh, "%s shares its mesh" % piece)
	var booms := _meshes(mirror, first.arm_in)
	t.check(booms[0].mesh == _meshes(mirror, first.arm_out)[0].mesh, "both booms share one mesh")


## Each piece stands as tall as the look's (a motor post to the top of the lamp knob behind it).
func _check_heights(t: TestContext, mirror: MeshCarrier, checkpoint: Checkpoint) -> void:
	for expected: Array in [
		["motor_post_in", 44.0], ["latch_post", 56.0], ["side_barrier_0", 23.6],
		["side_fence", 56.0], ["booth", 75.5],
	]:
		var box := _own_box(mirror, checkpoint.get_node(expected[0]))
		t.expect_near(box.end.y, expected[1], 0.6, "%s stands as tall" % expected[0])


## Shut: each boom level at the arms' height, its tip short of the middle, its counterweight past
## its pivot, in red and white; the leaf across the gate's opening.
func _check_shut(t: TestContext, mirror: MeshCarrier, checkpoint: Checkpoint) -> void:
	for pair: Array in [[checkpoint.arm_in, -1.0], [checkpoint.arm_out, 1.0]]:
		var arm: Node2D = pair[0]
		var side: float = pair[1]
		var box := _own_box(mirror, arm)
		var tip := box.position.x if side > 0.0 else box.end.x
		var tail := box.end.x if side > 0.0 else box.position.x
		t.expect_near(tip, side * TIP_GAP, 0.5, "%s: its tip" % arm.name)
		var pivot: float = (Maps.frame().affine_inverse() * arm.global_position).x
		t.check((tail - pivot) * side > 15.0, "%s: a counterweight past its pivot" % arm.name)
		t.expect_near(
			box.get_center().y,
			ARM_HEIGHT,
			1.0,
			"%s: level at the arms' height" % arm.name,
		)
		t.expect_near(box.get_center().z, Maps.ARM_Y, 1.0, "%s: at the arms' depth" % arm.name)
		var colours := _colours(mirror, arm)
		t.check(_has(colours, RED) and _has(colours, WHITE), "%s: red and white" % arm.name)
	var leaf := _own_box(mirror, checkpoint.gate)
	t.expect_near(leaf.position.x, Maps.GATE["from"] + 7.0, 1.0, "the leaf from its latch end")
	t.expect_near(leaf.end.x, Maps.GATE["to"], 1.0, "to its hinge")
	t.expect_near(leaf.get_center().z, Maps.GATE["y"], 1.0, "across the gate's line")


## Open: each boom stands up over its pivot; the leaf swings out of the district's way, square to
## the line.
func _check_open(t: TestContext, mirror: MeshCarrier, checkpoint: Checkpoint) -> void:
	for arm: Node2D in [checkpoint.arm_in, checkpoint.arm_out]:
		var box := _own_box(mirror, arm)
		t.check(box.end.y > 150.0, "%s: the boom stands up (top %.0f)" % [arm.name, box.end.y])
		t.check(box.size.x < 60.0, "%s: out of its lane (%.0f wide)" % [arm.name, box.size.x])
	var leaf := _own_box(mirror, checkpoint.gate)
	t.check(leaf.position.z < Maps.GATE["y"] - 30.0, "the leaf swings out (%.0f)" % leaf.position.z)
	t.check(leaf.size.x < 12.0, "and stands open (%.0f wide)" % leaf.size.x)


func _meshes(mirror: MeshCarrier, body: Node) -> Array:
	var out: Array = []
	for proxy: Node3D in mirror.proxies_of(body):
		if proxy is MeshInstance3D:
			out.append(proxy)
		out.append_array(proxy.find_children("*", "MeshInstance3D", true, false))
	return out


## The box round `body`'s meshes in the checkpoint's own frame, px: x across, y up, z the own y.
func _own_box(mirror: MeshCarrier, body: Node) -> AABB:
	var back := Maps.frame().affine_inverse()
	var out := AABB()
	var started := false
	for node: MeshInstance3D in _meshes(mirror, body):
		var box := node.mesh.get_aabb()
		for i in 8:
			var point := node.global_transform * box.get_endpoint(i) / RenderConfig.unit
			var own := back * Vector2(point.x, point.z)
			var at := Vector3(own.x, point.y, own.y)
			out = out.expand(at) if started else AABB(at, Vector3.ZERO)
			started = true
	return out


func _colours(mirror: MeshCarrier, body: Node) -> PackedColorArray:
	var out := PackedColorArray()
	for node: MeshInstance3D in _meshes(mirror, body):
		out.append_array(node.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
	return out


func _has(colours: PackedColorArray, wanted: Color) -> bool:
	for colour in colours:
		var drawn := colour.linear_to_srgb()
		if absf(drawn.r - wanted.r) + absf(drawn.g - wanted.g) + absf(drawn.b - wanted.b) < 0.05:
			return true
	return false
