extends Node2D
## Test probe (not a test): a plan handle (`TwinSpace.BODIES`) that can die (it has a `health`
## with a `died` signal, as a character has), to prove what the mirror does with its mesh when it
## dies (`tests/art/mirror_mesh_lifecycle_test.gd`).

## Its health: only the `died` signal, which is never emitted (the mirror has to see it exist, as it
## does on a character).
var health := CharacterHealth.new(self)


func _init() -> void:
	add_to_group(TwinSpace.BODIES)
