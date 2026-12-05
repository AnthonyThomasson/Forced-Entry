extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `reload` primitive's module: stand and swap in a fresh magazine,
## then re-decide.

## Its reload has been seen to begin, so the leaf ends when the reload does.
var _started := false


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)


## Stand and swap magazines, its eyes where the watch stage puts them (a threat, else the doors);
## when the reload ends (or can't start) the task is resolved and the NPC re-decides. A reload
## refused while the previous leaf's run is still winding down is retried the next tick.
func step(_delta: float) -> void:
	var character: Node = host.character
	character.movement.move_input = Vector2.ZERO
	if character.weapon.ammo.is_reloading():
		_started = true
		return
	if not _started:
		var gun: int = character.inventory.gun_slot()
		if gun >= 0:
			character.inventory.select_slot(gun)
		character.weapon.ammo.reload()
		if character.weapon.ammo.is_reloading():
			_started = true
			return
		if character.movement.is_running():
			return
	var task: RefCounted = behavior.task
	task.drop_to_hold()
	task.resolved = true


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
