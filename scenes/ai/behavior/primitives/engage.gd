extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `engage` primitive's module: walk to the anchor firing at will,
## then fight from it. What a fight shares with a melee (the engaged contact, taking the fight up,
## where it is held, when it is asked again) is the fight part's (`behavior_fight.gd`).

## The waypoint the walk goes by before the leaf's point (a flank's route bends round the target by
## it), `Vector2.INF` once passed or when the leaf has none.
var _via := Vector2.INF


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## Take the leaf's waypoint and take up the fight; false when the target was lost while deciding.
func begin() -> bool:
	_via = behavior.task.params.get("via", Vector2.INF)
	return behavior.fight.adopt_fight()


## Walk to the chosen spot (shooting on the way when a line opens; by its waypoint first when the
## flank's route bends round the target, `_via`), then fight from it — peek-and-cover, or
## an ambush that holds the covered spot and fires the moment a line opens. Its confinement keeps
## where it fights (the fight part's `hold_ground` against a contact where it may not act).
func step(delta: float) -> void:
	var fight: RefCounted = behavior.fight
	if fight.engage_id == 0:
		_stand()
		return
	fight.face_target()
	if not behavior.task.arrived:
		_walk_in()
		if not behavior.task.arrived:
			return
	if behavior.task.params.get("style", &"peek_cover") == &"ambush":
		host.combat.ambush(fight.engage_node, fight.engage_pos)
		return
	host.combat.peek_cover(delta, fight.engage_node, fight.engage_pos)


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
	if not behavior.task.arrived:
		return "running into position" if behavior.gait.running else "moving into position"
	if behavior.task.params.get("style", &"peek_cover") == &"ambush":
		return "in ambush, waiting for a shot"
	return "in position, %s" % ("ducking behind cover"
			if host.combat.phase == "cover"
			else "looking for a shot")


## One tick of the walk into position: by the waypoint first, then to the spot. Once there the task
## has arrived, and the tactic gets its full run from here.
func _walk_in() -> void:
	var task: RefCounted = behavior.task
	var loco: Node = host.loco
	if _via != Vector2.INF:
		# The route offered bends round the target by this waypoint: walk it, not the plain one.
		if not loco.reached(_via):
			loco.move_to(_via)
			return
		_via = Vector2.INF
	task.arrived = loco.reached(task.point)
	if not task.arrived:
		loco.move_to(task.point)
		return
	task.tactic_timer = host.tuning.decision.tactic_interval
	host.perception.note_engaged()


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


	## Its style, combat phase and, in position, where the peek-and-cover cycle goes.
	func combat() -> Dictionary:
		var fight_combat: RefCounted = behavior.host.combat
		return {
			"style": behavior.task.params.get("style", &"peek_cover"),
			"combat_phase": fight_combat.phase,
			"combat_dest": (fight_combat.dest
					if behavior.task.arrived and fight_combat.dest != Vector2.ZERO
					else null),
		}
