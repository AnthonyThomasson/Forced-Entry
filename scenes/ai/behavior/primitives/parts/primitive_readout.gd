extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's read-outs, the base: nothing to show. A part of a
## `Primitive`; it holds its Behavior (a node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## Whether it is covering a room by sight (the search debug overlay).
func covering() -> bool:
	return false


## The investigation lead it has reached, or "".
func reached_lead() -> String:
	return ""


## The keys of `Behavior.fight.debug_combat` that only it fills.
func combat() -> Dictionary:
	return {}


## The throw about to be made, `{ from, to, kind, radius }`, or {}.
func throw_plan() -> Dictionary:
	return {}
