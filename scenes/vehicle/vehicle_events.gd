extends RefCounted
## Vehicles domain: the `vehicle` EventBus topic (interface 10), posted by a vehicle's parts.


## Post a `vehicle` event of `vehicle` at `stage`, at `where`, with `extra` fields.
static func post(vehicle: Node2D, stage: StringName, where: Vector2, extra := {}) -> void:
	var data := { "position": where, "kind": vehicle.kind, "stage": stage }
	data.merge(extra)
	EventBus.post(&"vehicle", data)
