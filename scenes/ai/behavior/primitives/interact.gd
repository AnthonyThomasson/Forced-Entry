extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `interact` primitive's module: walk to an object, run its
## interaction and hold it. An interaction started outlives its leaf (a new order, a drop to hold),
## so its module goes on holding it: the errand part (`behavior_errand.gd`) keeps it as the
## interaction in hand (`interaction`) until another starts.

## Committed to the interaction it started.
var in_interaction := false
## Seconds left before ending it.
var interaction_timer := 0.0
## The object to approach and use, else null.
var _target: Node
## The interaction id to run on it.
var _id := ""
## It has faced the object for a frame: facing settles before it acts.
var _armed := false


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior, self)


## Take the leaf's object and interaction.
func begin() -> bool:
	_target = behavior.task.params.get("object")
	_id = behavior.task.params.get("id", "")
	return true


## Walk to the chosen object facing it (or a known hostile, to keep eyes on them); once its action
## is in reach, face it, run it and hold the interaction. Ends (and re-decides) if the object is
## gone or the action can't start.
func step(_delta: float) -> void:
	var task: RefCounted = behavior.task
	var character: Node = host.character
	if _target == null or not is_instance_valid(_target):
		task.drop_to_hold()
		task.resolved = true
		character.movement.move_input = Vector2.ZERO
		return
	if not _in_reach():
		var hostiles: Array = behavior.fight.hostiles
		character.movement.aim_point = (hostiles[0]["pos"]
				if not hostiles.is_empty()
				else _target.global_position)
		host.loco.move_to(_target.global_position)
		return
	character.movement.move_input = Vector2.ZERO
	# face the object to perform the interaction
	character.movement.aim_point = _target.global_position
	if not _armed:
		_armed = true  # Let facing settle before acting.
		return
	if character.use.interact_with(_target, _id):
		in_interaction = true
		interaction_timer = host.tuning.decision.interaction_dwell
		behavior.errand.interaction = self
	else:
		task.drop_to_hold()
		task.resolved = true


## Advance the interaction it started: hold it until its dwell runs out, the character leaves it, an
## evade begins or the controller forces a rethink (`force`); then end it and flag the task
## resolved. Returns true while the NPC is STILL interacting (the controller should do nothing more
## this tick).
func service(delta: float, force: bool) -> bool:
	var character: Node = host.character
	if not in_interaction:
		return false
	interaction_timer -= delta
	if (force
			or not character.use.is_busy()
			or interaction_timer <= 0.0
			or behavior.grenades.evading()):
		character.use.end_interaction()
		in_interaction = false
		# Pick the next step right away rather than wait out the cadence.
		behavior.task.resolved = true
		return false
	return true


## In progress as long as it runs.
func ongoing() -> bool:
	return true


## It holds until it completes or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.task.commit_timer <= 0.0


## Still walking to its object.
func walking() -> bool:
	return (not behavior.errand.in_interaction()
			and _target != null
			and is_instance_valid(_target)
			and not _in_reach())


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## Walking to it, or using it.
func progress() -> String:
	return "using it" if behavior.errand.in_interaction() else "walking to it"


## Where its object stands (null: it is gone, or has no spot).
func object_pos() -> Variant:
	if is_instance_valid(_target) and _target is Node2D:
		return (_target as Node2D).global_position
	return null


## Whether the chosen interaction on its object is currently reachable (lets the approach stop and
## the action begin).
func _in_reach() -> bool:
	for entry in host.character.use.interactions_in_reach():
		if entry["object"] != _target:
			continue
		for spec in entry["specs"]:
			if spec.get("id", "") == _id:
				return true
	return false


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
		return { "object_pos": _module().object_pos() }
