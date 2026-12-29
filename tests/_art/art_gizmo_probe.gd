extends Node2D
## Test probe (not a test): a plan handle (`TwinSpace.BODIES`) of a kind no domain of the game has,
## to prove the mirror obeys the rules its registered `BodyKind` states
## (`tests/art/mirror_registry_test.gd`). It says its finer builder key, whether it rides, and can
## die.

@warning_ignore("unused_signal")  # the test emits it
signal died

var finer := &""
var riding := false


func _init() -> void:
	add_to_group(TwinSpace.BODIES)
