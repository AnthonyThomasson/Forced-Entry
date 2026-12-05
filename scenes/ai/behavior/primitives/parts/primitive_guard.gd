extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's walk (`Primitive.walking`) as the entry guard sees
## it, the base: a walk the guard leaves alone. The shared rules (the guard on, a retreat exempt,
## under fire) are the entries part's (`behavior_entries.gd`). A part of a `Primitive`; it holds its
## Behavior (a node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## Whether the walk of a leaf of it with `params`, running or not, is one the guard covers: it goes
## in by entry at a doorway into a room not cleared (E9).
func covers(_params: Dictionary) -> bool:
	return false


## Whether the walk of a leaf of it with `params` keeps out of the doorway views (E18): as the guard
## covers it.
func keeps_out(params: Dictionary) -> bool:
	return covers(params)


## Whether the guard may turn the walk into an entry at the stage the running leaf is on (E9);
## keeping out of the views goes on whatever this says.
func enters() -> bool:
	return true


## The crossing its walk takes no way through (`LocoDoors.avoid_entering`, `opening>room`), or "".
func avoid_entering() -> String:
	return ""
