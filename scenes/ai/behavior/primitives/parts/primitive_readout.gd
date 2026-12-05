extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's read-outs, the base: nothing to show. A part of a
## `Primitive`; it holds its Behavior (a node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node
## The module it reads for, held weakly (the module holds it); null for one that needs none.
var _of: WeakRef


func _init(npc_behavior: Node, of_module: RefCounted = null) -> void:
	behavior = npc_behavior
	_of = weakref(of_module)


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


## The running tactical entry (`Entry.debug`), or {}.
func entry_debug() -> Dictionary:
	return {}


## The running tactical entry as world-space data (`Entry.debug_view`), or {}.
func entry_view() -> Dictionary:
	return {}


## The `combat` keys of a leaf walking to its `point` param, that point as asked for and as snapped
## onto the navmesh; {} with none. A primitive that walks there puts them in its `combat`, and the
## targets overlay draws them.
func _destination() -> Dictionary:
	var task: RefCounted = behavior.task
	if not task.params.has("point"):
		return {}
	return { "requested_point": task.params["point"], "point": task.point }


## The module it reads for, for a read-out that forwards to it.
func _module() -> Variant:
	return _of.get_ref()
