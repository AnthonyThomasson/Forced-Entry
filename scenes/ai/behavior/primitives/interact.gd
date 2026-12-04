extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `interact` primitive's module: walk to an object, run its
## interaction and hold it. The errand is the errand part's (`behavior_errand.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Take the leaf's object and interaction.
func begin() -> bool:
	behavior.errand.target_obj = behavior.task.params.get("object")
	behavior.errand.interact_id = behavior.task.params.get("id", "")
	return true


## Walk to the object, or run and hold its interaction.
func step(_delta: float) -> void:
	behavior.errand.apply_interact()


## In progress as long as it runs.
func ongoing() -> bool:
	return true


## It holds until it completes or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.task.commit_timer <= 0.0


## Still walking to its object.
func walking() -> bool:
	var errand: RefCounted = behavior.errand
	return (not errand.in_interaction
			and errand.target_obj != null
			and is_instance_valid(errand.target_obj)
			and not errand.interaction_in_reach())


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## Walking to it, or using it.
func progress() -> String:
	return "using it" if behavior.errand.in_interaction else "walking to it"


class Gaze:
	extends PrimitiveGaze


	## An interaction has its own gaze.
	func own() -> bool:
		return true


class Guard:
	extends PrimitiveGuard


	## A walk the guard covers.
	func covers(_params: Dictionary) -> bool:
		return true


	## Its walk to the object, and the use of it (which steers nowhere).
	func covers_walk() -> bool:
		return true


	## Unless it is a retreat (`entry_guard` off).
	func keeps_out_of_views() -> bool:
		return bool(behavior.task.params.get("entry_guard", true))


class Readout:
	extends PrimitiveReadout


	## Where its object stands.
	func combat() -> Dictionary:
		return { "object_pos": behavior.fight.object_pos() }
