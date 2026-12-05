extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `entry` primitive's module: a tactical entry through a doorway, the
## NPC's own order or a detour of the entry guard. Its lifecycle is `EntryRun`'s (`entry_run.gd`),
## its choreography `Entry`'s (`entry.gd`).

## The entry's state (what it is doing, `EntryState.Doing`).
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
## Distance (px) from its doorway under which an entry approach runs every frame.
const ENTRY_FAR := 200.0


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## One tick of the entry, with what the NPC sees (`EntryRun.tick`).
func step(delta: float) -> void:
	behavior.entry_run.tick(delta, not host.watch.threat.is_empty(), _hostile_in_view())


## While its entry is under way, or about to begin.
func ongoing() -> bool:
	return behavior.entry_run.running()


## An entry ends itself: the room clear, or the entry given up.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return false


## Its approach to its slot only.
func walking() -> bool:
	return behavior.entry_run.doing() == EntryState.Doing.APPROACHING


## It re-plans its own walk (`Entry.way_blocked`); when it gives the entry up it re-decides, or, as
## a detour, hands the walk back to the order it paused.
func way_blocked() -> void:
	if behavior.entry_run.way_blocked() and behavior.task.resolved:
		behavior.task.resolve_reason = "way blocked"


## Crossing a doorway, or throwing the bang.
func committed() -> bool:
	return behavior.entry_run.entry.committed()


## Whether the entry is at a point a frame late would show: not its approach while it is still far
## from the doorway (`ENTRY_FAR`), whose walk a beat carries as well as any, and whose guard reads a
## beat apart move a covering by a few pixels only.
func every_frame() -> bool:
	var state: RefCounted = behavior.entry_run.entry.state
	if (behavior.entry_run.doing() != EntryState.Doing.APPROACHING
			or behavior.entry_run.order()["paused"]
			or state.geo.is_empty()):
		return true
	var here: Vector2 = host.character.global_position
	return here.distance_to(state.geo["pos"]) < ENTRY_FAR


## The entry's phase.
func progress() -> String:
	return behavior.entry_run.entry.state.progress()


## It is the entry.
func runs_entry() -> bool:
	return true


## A frag entry's thrower (LD14) radios its frag as any thrown frag, the tick after it left the hand
## (`Entry.take_thrown`).
func poll_throw() -> void:
	var thrown: Dictionary = behavior.entry_run.entry.take_thrown()
	if not thrown.is_empty():
		behavior.grenades.note_thrown(thrown)


## The stun (or frag, its slot out of the zone) a bang entry threw into its room: the stack holds
## turned away from the door for it already.
func defers_evade(plan: Dictionary) -> bool:
	return behavior.entry_run.entry.expects_burst(plan)


## Whether a hostile stands in view for the entry's purposes (E14): the threat holding the NPC's
## eyes is seen now, or was a moment ago (`tuning.watch.lost_gaze` s), and there is a line of fire
## to it from here, so it can be engaged from outside. A hostile remembered from longer ago, or one
## seen but behind a wall or out of range (nothing to engage it with from outside), does not hold an
## entry outside.
func _hostile_in_view() -> bool:
	return (not host.watch.threat.is_empty()
			and (bool(host.watch.threat["visible"])
					or float(host.watch.threat["age"]) <= host.tuning.watch.lost_gaze)
			and host.combat.has_line_of_fire(host.watch.threat))


class Gait:
	extends PrimitiveGait


	## Its slot held for the frag the stack threw into the room (LD14).
	func posture(_in_fight: bool) -> StringName:
		return &"crouch" if behavior.entry_run.entry.holds_crouched() else &"stand"


	## Never: an entrant walks with its gun up from the moment it heads for the door.
	func may_run() -> bool:
		return false


	## No: the leash break reads an entry as no walk it chose (a guard's detour, under COMBAT).
	func leash_waits() -> bool:
		return false


class Gaze:
	extends PrimitiveGaze


	## Turned away from the door for the stun.
	func own() -> bool:
		return behavior.entry_run.doing() == EntryState.Doing.BANGING


class Guard:
	extends PrimitiveGuard


	## Its approach to its stack keeps out, though the guard turns no entry into another.
	func keeps_out(_params: Dictionary) -> bool:
		return true


	## The crossing it enters by, its walk to it taking no way through there.
	func avoid_entering() -> String:
		var state: RefCounted = behavior.entry_run.entry.state
		return "%s>%s" % [state.opening, state.into] if state.opening != "" else ""


class Readout:
	extends PrimitiveReadout


	## Clearing the room by sight.
	func covering() -> bool:
		return behavior.entry_run.doing() == EntryState.Doing.CLEARING


	## The running entry.
	func entry_debug() -> Dictionary:
		return behavior.entry_run.entry.debug()


	## The running entry as world-space data.
	func entry_view() -> Dictionary:
		return behavior.entry_run.entry.debug_view()
