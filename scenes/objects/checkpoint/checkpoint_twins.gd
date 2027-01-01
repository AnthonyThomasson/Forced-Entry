class_name CheckpointTwins
extends RefCounted
## Objects domain, the 3D bodies of a checkpoint for the twin space (`TwinSpace`, interface 29): a
## driven body for each arm and the gate, a still one for the unseen line and one for each still
## piece of hardware (`CheckpointSolid`). `register` adds the
## hook Main and the tests wire into the space (through `ObjectTwins.register`).


## Add the hook to `space`.
static func register(space: TwinSpace) -> void:
	space.builders.append(Callable(CheckpointTwins, &"build"))


## The twin of `node` if it is a checkpoint's part or line, else null.
static func build(node: Node2D) -> Node3D:
	if node is CheckpointLine:
		return _line(node as CheckpointLine)
	if node is CheckpointSolid:
		return _solid(node as CheckpointSolid)
	if not node is CheckpointPart:
		return null
	var part := node as CheckpointPart
	var body := CheckpointPartBody.new(part)
	body.add_child(part.twin_shape())
	var stopper := part.stopper_shape()
	if stopper != null:
		body.add_stopper(stopper)
	return body


## A still piece's body, on the layer it says.
static func _solid(solid: CheckpointSolid) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = solid.twin_layer()
	body.collision_mask = 0
	for shape in solid.twin_shapes():
		body.add_child(shape)
	if solid.kind == CheckpointSolid.BARRIER:
		body.set_meta(TwinSpace.WALLED_META, true)  # a run's wall covers it, its own or not
	var stopper := solid.stopper_shape()
	if stopper != null:
		var wall := StaticBody3D.new()
		wall.collision_layer = PhysicsLayers.TWIN_BARRIER
		wall.collision_mask = 0
		wall.set_meta(TwinSpace.OWNER_META, solid)  # a vehicle it stops has met the run's barriers
		wall.add_child(stopper)
		body.add_child(wall)
	return body


## The line's still wall: across the whole opening and a little into each wall face, from the floor
## well over any vehicle.
static func _line(line: CheckpointLine) -> Node3D:
	var thick := CheckpointPartConfig.line_thickness
	var wide := line.half_width + thick
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.TWIN_UNSEEN
	wall.collision_mask = 0
	wall.add_child(TwinShapes.box(
		Rect2(-wide, -thick * 0.5, wide * 2.0, thick),
		Transform2D.IDENTITY,
		0.0,
		CheckpointPartConfig.line_height,
	))
	return wall
