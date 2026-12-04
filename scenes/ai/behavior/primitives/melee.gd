extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `melee` primitive's module: close on the target and punch. What a
## fight shares with an engage is the fight part's (`behavior_fight.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Take up the fight; false when the target was lost while deciding.
func begin() -> bool:
	return behavior.fight.adopt_fight()


## Close to punch range and swing on the fire cooldown (no cover cycle for fists). While holding
## ground it won't chase a contact where its confinement does not let it act — it only swings if one
## is already in reach.
func step(_delta: float) -> void:
	var fight: RefCounted = behavior.fight
	if fight.engage_id == 0:
		_stand()
		return
	fight.face_target()
	host.combat.melee(fight.engage_pos)


## A fight is in progress as long as it runs.
func ongoing() -> bool:
	return true


## It re-asks its tactic on the tactic clock or when the engagement lapses.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.fight.wants_decision()


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## A fight is pointless without one.
func needs_target() -> bool:
	return true


## Closing in, or running in.
func progress() -> String:
	return "running in to punch" if behavior.gait.running else "closing in to punch"


## It closes on its target: no walk round it.
func ignored_body() -> int:
	return behavior.fight.engage_id


class Gait:
	extends PrimitiveGait


	## Closing in.
	func may_run() -> bool:
		return true


	## The target's last-known spot.
	func run_destination() -> Vector2:
		return behavior.fight.engage_pos


class Gaze:
	extends PrimitiveGaze


	## It aims at its target itself.
	func own() -> bool:
		return true


class Readout:
	extends PrimitiveReadout


	## Its combat phase.
	func combat() -> Dictionary:
		return { "combat_phase": behavior.host.combat.phase }
