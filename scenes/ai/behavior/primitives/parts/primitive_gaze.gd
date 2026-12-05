extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's gaze, the base: what the watch stage (`watch.gd`,
## `docs/gaze-and-fire.md`) asks it. A part of a `Primitive`; it holds its Behavior (a node, so no
## reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## Whether it keeps its own gaze this tick, so the watch stage leaves it be.
func own() -> bool:
	return false


## Whether it leaves the NPC standing with nowhere in particular to look.
func resting() -> bool:
	return false


## The doorway point (a `Vector2`) a resting NPC keeps its gun on; null to turn among its room's
## doorways.
func door() -> Variant:
	return null
