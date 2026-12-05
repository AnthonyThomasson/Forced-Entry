extends "res://scenes/ai/behavior/primitives/defend.gd"
## AI BEHAVIOUR sub-domain — the `ambush` primitive's module (LD15): the defend module's walk and
## hold at its post, crouched once there, as long as its order is live.


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = AmbushGait.new(npc_behavior)


## It holds its post as long as the order stands; first contact ends the order (D18), and the NPC
## then fights on its own.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return (not behavior.orders.live()
			or (not behavior.task.arrived and behavior.task.commit_timer <= 0.0))


## On its way to its post, or waiting there.
func progress() -> String:
	return "waiting in ambush" if behavior.task.arrived else "on the way to its post"


## At its post with its order live: its trigger is read every frame.
func primed() -> bool:
	return behavior.task.arrived and behavior.orders.live()


class AmbushGait:
	extends Gait


	## Waiting at its post, low (LD15).
	func posture(_in_fight: bool) -> StringName:
		return &"crouch" if behavior.task.arrived else &"stand"
