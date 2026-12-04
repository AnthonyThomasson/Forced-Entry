extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `entry` primitive's module: a tactical entry through a doorway, the
## NPC's own order or a detour of the entry guard. Its lifecycle is `EntryRun`'s (`entry_run.gd`),
## its choreography `Entry`'s (`entry.gd`).

## The entry's state (what it is doing, `EntryState.Doing`).
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior)


## One tick of the entry, with what the NPC sees (`EntryRun.tick`).
func step(delta: float) -> void:
	behavior.entry_run.tick(
		delta, not host.watch.threat.is_empty(), behavior.entries.hostile_in_view(),
	)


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


## Unless it is still far from its doorway (`gait.entry_close`).
func every_frame() -> bool:
	return behavior.gait.entry_close()


## The entry's phase.
func progress() -> String:
	return behavior.entry_run.entry.state.progress()


## It is the entry.
func runs_entry() -> bool:
	return true


## A frag entry's frag (LD14), radioed as any thrown frag.
func poll_throw() -> void:
	behavior.grenades.poll_entry_throw()


## The stun (or frag, its slot out of the zone) a bang entry threw into its room: the stack holds
## turned away from the door for it already.
func defers_evade(plan: Dictionary) -> bool:
	return behavior.entry_run.entry.expects_burst(plan)


class Gait:
	extends PrimitiveGait


	## Its slot held for the frag the stack threw into the room (LD14).
	func posture(_in_fight: bool) -> StringName:
		return &"crouch" if behavior.entry_run.entry.holds_crouched() else &"stand"


class Gaze:
	extends PrimitiveGaze


	## Turned away from the door for the stun.
	func own() -> bool:
		return behavior.entry_run.doing() == EntryState.Doing.BANGING


class Guard:
	extends PrimitiveGuard


	## Its approach to its stack; the pie and the crossing are the entry's own.
	func keeps_out_of_views() -> bool:
		return behavior.entry_run.doing() == EntryState.Doing.APPROACHING


class Readout:
	extends PrimitiveReadout


	## Clearing the room by sight.
	func covering() -> bool:
		return behavior.entry_run.doing() == EntryState.Doing.CLEARING
