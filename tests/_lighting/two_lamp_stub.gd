extends Node2D
## Test stand-in (not a test): a piece with two lights of one colour, which it can change, saying
## so with `lights_changed` (interface 20).

signal lights_changed

var colour := Color.RED


func get_lights() -> Array:
	return [_light(Vector2(-40.0, 0.0)), _light(Vector2(40.0, 0.0))]


## Show `to` from now on.
func turn(to: Color) -> void:
	colour = to
	lights_changed.emit()


func _light(at: Vector2) -> Dictionary:
	return { "offset": at, "colour": colour, "energy": 1.0, "radius": 80.0 }
