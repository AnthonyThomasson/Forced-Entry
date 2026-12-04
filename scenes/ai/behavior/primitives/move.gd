extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `move` primitive's module: walk to a point or into a room, and with
## `look_around` cover the room by sight. Its walk is the errand part's (`behavior_errand.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Walk there, or cover the room by sight.
func step(delta: float) -> void:
	behavior.errand.apply_move(delta)


## Until it arrives.
func ongoing() -> bool:
	return not behavior.task.arrived


## Held through room coverage, which ends itself (all seen, or the budget runs out); else until it
## completes or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return not readout.covering() and behavior.task.commit_timer <= 0.0


## Not one chosen under COMBAT: an advance, a retreat, a locate is part of the fight.
func walking() -> bool:
	return not behavior.in_combat()


## Until it arrives.
func walk_pending() -> bool:
	return not behavior.task.arrived


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## A move aimed at its target is pointless without one.
func needs_target() -> bool:
	return behavior.task.params.get("aim") == &"target"


## En route, or there.
func progress() -> String:
	if behavior.task.arrived:
		return "reached it"
	return "running" if behavior.gait.running else "en route"


class Gait:
	extends PrimitiveGait


	## On its way, but not a room search.
	func may_run() -> bool:
		return not (behavior.task.arrived or behavior.task.look_around)


class Gaze:
	extends PrimitiveGaze


	## Arrived and not covering the room by sight.
	func resting() -> bool:
		return behavior.task.arrived and not behavior.task.look_around


class Guard:
	extends PrimitiveGuard


	## A walk the guard covers.
	func covers(_params: Dictionary) -> bool:
		return true


	## Not once it holds at the destination, or covers the room by sight.
	func covers_walk() -> bool:
		return not behavior.task.arrived


	## Unless it is a retreat (`entry_guard` off).
	func keeps_out_of_views() -> bool:
		return bool(behavior.task.params.get("entry_guard", true))


class Readout:
	extends PrimitiveReadout


	## A search move covering the room it has arrived in.
	func covering() -> bool:
		return behavior.task.look_around and behavior.task.arrived and not behavior.task.resolved


	## The leaf's `lead`, once arrived.
	func reached_lead() -> String:
		return str(behavior.task.params.get("lead", "")) if behavior.task.arrived else ""
