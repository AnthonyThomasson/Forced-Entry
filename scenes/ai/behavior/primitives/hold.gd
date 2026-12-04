extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `hold` primitive's module, and the one a name with no module of its
## own gets: stand and watch. Standing is the errand part's (`behavior_errand.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Stand.
func step(_delta: float) -> void:
	behavior.errand.apply_hold()


class Gait:
	extends PrimitiveGait


	## It fights in place: crouched in a fight.
	func posture(in_fight: bool) -> StringName:
		return &"crouch" if in_fight else &"stand"


class Gaze:
	extends PrimitiveGaze


	## Always: it stands and watches.
	func resting() -> bool:
		return true


class Readout:
	extends PrimitiveReadout


	## The nearest hostile it watches.
	func combat() -> Dictionary:
		var hostiles: Array = behavior.fight.hostiles
		return { "watch_pos": hostiles[0]["pos"] } if not hostiles.is_empty() else {}
