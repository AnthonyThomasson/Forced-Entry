extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `reload` primitive's module: stand and swap in a fresh magazine,
## then re-decide. The reload is the fight part's (`behavior_fight.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)


## No reload seen to begin yet.
func begin() -> bool:
	behavior.fight.reload_started = false
	return true


## Stand and swap magazines.
func step(_delta: float) -> void:
	behavior.fight.apply_reload()


## While the character reloads.
func ongoing() -> bool:
	return behavior.fight.reloading


## It holds until the reload ends or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.task.commit_timer <= 0.0


## Reloading.
func progress() -> String:
	return "reloading"


class Gait:
	extends PrimitiveGait


	## It stands its ground: crouched in a fight.
	func posture(in_fight: bool) -> StringName:
		return &"crouch" if in_fight else &"stand"


class Gaze:
	extends PrimitiveGaze


	## Always: it stands and watches.
	func resting() -> bool:
		return true
