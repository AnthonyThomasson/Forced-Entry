extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `engage` primitive's module: walk to the anchor firing at will,
## then fight from it. The fight is the fight part's (`behavior_fight.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Take up the fight; false when the target was lost while deciding.
func begin() -> bool:
	return behavior.fight.adopt_fight()


## Walk into position, or fight from it.
func step(delta: float) -> void:
	behavior.fight.apply_engage(delta)


## A fight is in progress as long as it runs.
func ongoing() -> bool:
	return true


## Moving into position it holds until its safety cap; in position it re-asks its tactic.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	if not behavior.task.arrived:
		return behavior.task.commit_timer <= 0.0
	return behavior.fight.wants_decision()


## Until it is in position.
func walk_pending() -> bool:
	return not behavior.task.arrived


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## A fight is pointless without one.
func needs_target() -> bool:
	return true


## Into position, in ambush, or peeking and ducking.
func progress() -> String:
	return behavior.fight.engage_progress()


class Gait:
	extends PrimitiveGait


	## In position, it fights in place: crouched in a fight.
	func posture(in_fight: bool) -> StringName:
		return &"crouch" if in_fight and behavior.task.arrived else &"stand"


	## On its way into position.
	func may_run() -> bool:
		return not behavior.task.arrived


class Gaze:
	extends PrimitiveGaze


	## In position it fights its own target and aims at it itself.
	func own() -> bool:
		return behavior.task.arrived


class Guard:
	extends PrimitiveGuard


	## A walk the guard covers.
	func covers(_params: Dictionary) -> bool:
		return true


	## On its way and repositioning in position alike.
	func covers_walk() -> bool:
		return true


	## Unless it is a retreat (`entry_guard` off).
	func keeps_out_of_views() -> bool:
		return bool(behavior.task.params.get("entry_guard", true))


class Readout:
	extends PrimitiveReadout


	## Its style, combat phase and cover destination.
	func combat() -> Dictionary:
		return behavior.fight.engage_readout()
