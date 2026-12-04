extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `throw` primitive's module: the GRENADE tactic (G17), from the walk
## to the throw spot to the wait for the burst. The throw is the grenades part's
## (`behavior_grenades.gd`).

## The throw part, whose `Stage` the throw in hand is read by.
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Start the throw order.
func begin() -> bool:
	behavior.grenades.begin_throw_order()
	return true


## Walk, aim, throw, or wait for the burst.
func step(delta: float) -> void:
	behavior.grenades.apply_throw(delta)


## The walk to the throw spot goes on from where a detour's entry left it.
func resume() -> void:
	behavior.grenades.begin_throw_order()


## In progress as long as it runs.
func ongoing() -> bool:
	return true


## It holds until the throw is over or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.task.commit_timer <= 0.0


## Its walk to the throw spot only.
func walking() -> bool:
	return host.combat.throw.stage == Throw.Stage.WALK


## Its walk to the throw spot.
func walk_pending() -> bool:
	return host.combat.throw.stage == Throw.Stage.WALK


## Still walking to its throw spot or closing on its spot (not once the wind-up has begun): given
## up, and the NPC re-decides.
func way_blocked() -> void:
	if host.combat.throw.stage in [Throw.Stage.WALK, Throw.Stage.AIM]:
		behavior.grenades.end_throw()
		behavior.task.resolve_reason = "way blocked"


## With its arm drawn back: a grenade cannot be called back.
func committed() -> bool:
	return host.combat.throw.stage == Throw.Stage.WINDUP


## Every stage: a grenade a frame late would look wrong.
func every_frame() -> bool:
	return true


## Walking to the throw spot, throwing, or waiting for the burst.
func progress() -> String:
	return behavior.grenades.throw_progress()


## The leaf's `target_id`.
func offered_target(params: Dictionary) -> int:
	return int(params.get("target_id", 0))


## Whether its grenade has left the hand.
func poll_throw() -> void:
	behavior.grenades.poll_release()


## Its own grenade is about to leave the hand, toward the spot: thrown first, then the run.
func defers_evade(_plan: Dictionary) -> bool:
	return host.combat.throw.stage == Throw.Stage.WINDUP


class Gaze:
	extends PrimitiveGaze


	## Taking the grenade in hand and throwing it: aimed at the spot, not shot at the threat.
	func own() -> bool:
		return behavior.host.combat.throw.stage not in [Throw.Stage.WALK, Throw.Stage.AWAY]


	## Waiting out the fuse, the gun back in hand.
	func resting() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.AWAY


class Guard:
	extends PrimitiveGuard


	## A throw from a throw spot walks there.
	func covers(params: Dictionary) -> bool:
		return bool(params.get("walk", false))


	## On its walk to the throw spot: throwing where it stands, no walk.
	func covers_walk() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.WALK


	## On its walk to the throw spot.
	func keeps_out_of_views() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.WALK


class Readout:
	extends PrimitiveReadout


	## The throw about to be made.
	func throw_plan() -> Dictionary:
		return behavior.grenades.planned_throw()
