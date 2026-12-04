extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's walk as the entry guard sees it, the base: a
## primitive the guard leaves alone. The shared rules (the guard on, a retreat exempt, under fire)
## are the entries part's (`behavior_entries.gd`). A part of a `Primitive`; it holds its Behavior (a
## node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## Whether a leaf of it with `params`, running or not, is a walk the guard covers.
func covers(_params: Dictionary) -> bool:
	return false


## Whether the running leaf is on such a walk this tick.
func covers_walk() -> bool:
	return false


## Whether the walk it is on keeps out of the doorway views (E18).
func keeps_out_of_views() -> bool:
	return false


## The crossing its walk takes no way through (`LocoDoors.avoid_entering`, `opening>room`), or "".
func avoid_entering() -> String:
	return ""
