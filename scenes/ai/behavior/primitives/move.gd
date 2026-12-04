extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `move` primitive's module: walk to a point or into a room, and with
## `look_around` cover the room by sight (the errand part's `coverage`, `search_coverage.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior, self)


## Take whether the leaf covers the room it walks into by sight (`look_around`).
func begin() -> bool:
	behavior.task.look_around = bool(behavior.task.params.get("look_around", false))
	return true


## Walk to the destination (or into the destination room), aiming as the leaf asks (a threat in
## sight takes the eyes and the gun in the watch stage). A `look_around` move (search / explore)
## walks all the way to the interior point and, on arrival, COVERS the room by sight — turning and
## relocating until it has seen (near-)every sampled point (see `search_coverage.gd`) — before
## flagging the task resolved; any other move stops on arrival and flags resolved at once.
func step(delta: float) -> void:
	var task: RefCounted = behavior.task
	var character: Node = host.character
	if not task.arrived:
		_note_arrival()
	if not task.arrived:
		host.loco.move_to(task.point)
	elif not task.look_around:
		# Arrived: stand. (The last steering input would walk it on into the wall ahead.)
		character.movement.move_input = Vector2.ZERO
	else:
		if behavior.errand.coverage.step(delta):  # Look around until the room is covered by sight.
			task.look_around = false
			task.resolved = true
			var confinement: RefCounted = host.perception.confinement
			var covered: String = confinement.room_at(character.global_position)
			if covered != "":
				# Seen all of it: cleared, as by an entry.
				host.perception.entry.mark_cleared(covered)
		return
	behavior.errand.aim_move()


## Until it arrives.
func ongoing() -> bool:
	return not behavior.task.arrived


## Held through room coverage, which ends itself (all seen, or the budget runs out); else until it
## completes or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return not covering() and behavior.task.commit_timer <= 0.0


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


## Whether it is covering the room it has arrived in by sight: a search move, not yet through.
func covering() -> bool:
	return behavior.task.look_around and behavior.task.arrived and not behavior.task.resolved


## Whether a move still on its way has arrived (in its `arrive_room`, or at its point): a
## `look_around` move then begins covering the room, any other is resolved.
func _note_arrival() -> void:
	var task: RefCounted = behavior.task
	if task.arrive_room() != "" and not task.look_around:
		var here: Vector2 = host.character.global_position
		task.arrived = host.perception.confinement.room_at(here) == task.arrive_room()
	if not task.arrived:
		task.arrived = host.loco.reached(task.point)
	if task.arrived:
		if task.look_around:
			behavior.errand.coverage.begin()
		else:
			task.resolved = true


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


	## The move's own (`covering`).
	func covering() -> bool:
		return _module().covering()


	## The leaf's `lead`, once arrived.
	func reached_lead() -> String:
		return str(behavior.task.params.get("lead", "")) if behavior.task.arrived else ""
