extends Node2D
## Test probe (not a test): a plan handle (`TwinSpace.BODIES`) that can die (it has a `health`
## with a `died` signal, as a character has), to prove what the mirror does with its mesh when it
## dies: the test registers the kind that says so (`tests/art/mirror_mesh_lifecycle_test.gd`).

## Its health: only the `died` signal, which the test emits.
var health := CharacterHealth.new(self)


func _init() -> void:
	add_to_group(TwinSpace.BODIES)
