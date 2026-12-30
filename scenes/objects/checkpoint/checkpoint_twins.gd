class_name CheckpointTwins
extends RefCounted
## Objects domain, the 3D bodies of a checkpoint for the twin space (`TwinSpace`, interface 29): a
## driven body for each arm and the gate, and a still one for the unseen line. `register` adds the
## hook Main and the tests wire into the space (through `ObjectTwins.register`).


## Add the hook to `space`.
static func register(space: TwinSpace) -> void:
	space.builders.append(Callable(CheckpointTwins, &"build"))


## The twin of `node` if it is a checkpoint's part, else null.
static func build(node: Node2D) -> Node3D:
	if not node is CheckpointPart:
		return null
	var part := node as CheckpointPart
	var body := CheckpointPartBody.new(part)
	body.add_child(part.twin_shape())
	var stopper := part.stopper_shape()
	if stopper != null:
		body.add_stopper(stopper)
	return body
