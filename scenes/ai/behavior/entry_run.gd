extends RefCounted
## AI BEHAVIOUR sub-domain — the running entry's lifecycle, the one owner of it, over `Entry` (the
## doorway's choreography): an ENTER pending its first tick, the entry's ticks and its end, the
## order an entry detour paused (a whole `RunningLeaf`, swapped out of `task` and back), and a
## join's end. The entry guard (`behavior_entries.gd`) finds the detours and keeps the doorways left
## alone. Whatever else ends a running entry does it by `interrupt`. Others read what is running
## through `order()`, `doing()` and `running()`. Built once with its `Behavior`, it holds it (a
## node, so no reference cycle) for the running leaf, the body and its parts.

## The entry's state (what it is doing, `EntryState.Doing`).
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The orders part (whether an entry leaf is an ordered stack's, `Orders.ordered_entry`).
const Orders := preload("res://scenes/ai/behavior/behavior_orders.gd")
## The entry claim's wire format (whether an entry leaf is a join).
const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
## The base of the primitive modules, which say what a leaf is to the entry.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## The longest (s) an entry waits for the nav map its doorway's slots are laid on (`Entry.laid`),
## and the read of an ordered entry's way (the guard's `detour_first`) for the map round the
## doorway views, to be baked.
const ROUTE_WAIT := 2.0

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## The doorway's choreography (`entry.gd`).
var entry: RefCounted
## An ENTER leaf was adopted and its entry starts on the next tick (`tick`).
var pending := false
## The order an entry detour paused (`detour`); null when the entry is the NPC's own order, or
## none runs.
var paused: RunningLeaf
## A decision came back while the bang's thrower was committed to its throw: it is taken again once
## the stun is away.
var held := false
## The running join's end has been said (`_join_over`, LD25).
var join_done := false
## Why the last running entry was interrupted (&"" never): read by `debug_state()`, and nothing
## acts on it.
var interrupted := &""
## How long (s) the entry has waited for the nav map (`wait_for_map`).
var _route_wait := 0.0


func _init(npc_behavior: Node, npc_entry: RefCounted) -> void:
	behavior = npc_behavior
	host = npc_behavior.host
	entry = npc_entry


## Whether an entry is under way, or about to begin.
func running() -> bool:
	return pending or entry.state.running()


## What the entry is doing; one still pending is doing nothing yet (its progress reads as the
## approach, `EntryState.progress`).
func doing() -> EntryState.Doing:
	return entry.state.doing()


## The order the NPC is carrying out, `{ primitive, params, paused }`: the running leaf's, or while
## an entry detour holds it (`paused`) the paused order's.
func order() -> Dictionary:
	var leaf := order_task()
	return { "primitive": leaf.primitive, "params": leaf.params, "paused": paused != null }


## The leaf of the order the NPC is carrying out: the running one, or while an entry detour holds it
## the paused one.
func order_task() -> RunningLeaf:
	return behavior.task if paused == null else paused


## Whether the running detour's entry goes on when the order `leaf` replaces the one paused behind
## it (a fight that began, the same order decided again), so the entry is not torn down at its stack
## or in its threshold: it is committed, or the guard covers `leaf`.
func carries(leaf: Dictionary) -> bool:
	return (paused != null
			and (behavior.committed() or behavior.entries.guards(leaf, entry.state.into)))


## Take the new order `leaf`, which `take` writes into the running leaf: an ENTER is pending until
## the next tick. With a detour still running (`carries`; any other was interrupted first) the new
## order is paused behind it instead, and the detour runs on under the new order's path and labels.
func adopt(leaf: Dictionary, take: Callable) -> void:
	var task: RunningLeaf = behavior.task
	var detour_params: Dictionary = task.params
	var detour_pending := pending
	var carrying := paused != null
	# The order it replaces is gone: while the new one is written, `order()` reads that one.
	paused = null
	join_done = false
	take.call(leaf)
	if not carrying:
		pending = _runs_entry(task)
		return
	_pause(detour_params)
	pending = detour_pending


## Pause the running order and go through doorway `gate` (`{ opening, into, secure? }`) by tactical
## entry first. The order comes back when the entry ends. A paused ENTER of its own is given up
## (its stack is told) and starts afresh then. Into a room the NPC suspects (the shots' room among
## them), the entry is a bang one when the stack carries a stun (E17, `Entry.begin`).
func detour(gate: Dictionary) -> void:
	if _runs_entry(behavior.task):
		entry.end(&"abort")
	_pause({
		"opening": gate["opening"],
		"into": gate["into"],
		"secure": bool(gate.get("secure", false)),
	})
	pending = true


## Give a detour's entry up (the stack is told) and carry on with the paused order, which walks
## straight through. The doorway is left alone for a while.
func cancel_detour() -> void:
	behavior.entries.rearm(_detour_opening())
	pending = false
	entry.end(&"abort")
	_resume()


## End whatever entry runs, for `why` (&"new_order", &"no_decision", &"evade"): the only way
## anything outside it does. A detour's paused order is dropped, not resumed, and the doorway it
## was stacking at is left alone for a while, so a fight that cut the entry short does not restart
## it every decision; a pending entry never begins; and a stack that heard the claim is told
## (`Entry.end`).
func interrupt(why: StringName) -> void:
	if paused != null or running():
		interrupted = why
	if paused != null:
		behavior.entries.rearm(_detour_opening())
		paused = null
	pending = false
	entry.end(&"abort")


## Drop the begun entry before any of it was radioed (its claim still held back): nothing to take
## back.
func drop_unheard() -> void:
	entry.reset()


## Hold the NPC still while the nav map it needs is being baked (`baking`), at most `ROUTE_WAIT` s
## all told: true when this tick is spent waiting.
func wait_for_map(delta: float, baking: bool) -> bool:
	if not baking or _route_wait >= ROUTE_WAIT:
		return false
	_route_wait += delta
	host.character.movement.move_input = Vector2.ZERO
	return true


## One tick of the `entry` primitive, with what the NPC sees this tick (`Entry.step`): start the
## entry on the primitive's first tick, then run its phases (the watch stage shoots a threat in
## sight in every one of them). Done (the room clear, or the entry given up) → re-decide, or back to
## the paused order.
func tick(delta: float, gaze_held: bool, hostile_in_view: bool) -> void:
	var task: RunningLeaf = behavior.task
	if pending and _begin_pending(delta):
		return
	if entry.state.held_back:
		if behavior.entries.detour_first(delta):
			return
		# The way is clear: the entry begins again, from the claims heard meanwhile (others' held
		# back like its own), and its claim goes out.
		entry.reset()
		if not entry.begin(task.params):
			_finish()
			return
	if entry.step(delta, gaze_held, hostile_in_view):
		_finish()
		return
	if _join_over():
		# Its leader's stack went in and cleared the room without it (LD25, D26): it follows again
		# now, not once its entry would have ended. One inside holds the room until its entry ends.
		join_done = true
		task.resolved = true
		task.resolve_reason = "join over"
	if entry.holding_for_go():
		# Ready in its slot and held for the leader's go (LD13).
		behavior.orders.say_step("in_position")
	if held and not entry.throwing():
		# The stun is away (or the bang given up): the decision held off for it is taken now, from
		# where it stands.
		held = false
		task.resolved = true
		task.resolve_reason = "after the bang"


## The entry's walk is sealed (`Locomotion`'s `crowd.take_blocked`): it re-plans
## (`Entry.way_blocked`). True when it gave the entry up instead, which ends the run as `tick` does.
func way_blocked() -> bool:
	if not entry.way_blocked():
		return false
	_finish()
	return true


## Begin the pending entry on its first tick, once the doorway's slots are laid (or `ROUTE_WAIT` s
## have gone by), and hold an ordered stack's claim back while its way is read. True when the tick
## ends here: still waiting for the slots, or the entry could not begin (and is finished).
func _begin_pending(delta: float) -> bool:
	var task: RunningLeaf = behavior.task
	# The doorway's slots are laid once the nav map is baked: a stack claims nothing before.
	if wait_for_map(delta, not entry.laid(task.params)):
		return true
	pending = false
	_route_wait = 0.0
	if not entry.begin(task.params):
		if StackClaim.is_join(task.params):
			# No slot in its leader's stack (a dead end, E20): the join is refused and it follows
			# again (LD24, LD25).
			host.perception.orders.end(task.params.get("order_id"), "refused")
		_finish()
		return true
	entry.hold_claim_back(paused == null
			and Orders.ordered_entry(task.params)
			and doing() == EntryState.Doing.APPROACHING)
	return false


## The entry is over, or could not start. As the NPC's own order (ENTER) it resolves and the NPC
## re-decides. As a detour it hands the walk back to the order it paused, which carries on from
## where the entry left the NPC.
func _finish() -> void:
	var task: RunningLeaf = behavior.task
	held = false
	if paused == null:
		task.drop_to_hold()
		task.resolved = true
		return
	behavior.entries.detour_over(entry.state)
	_resume()


## Swap the running leaf for a detour's `entry` leaf with `params`, keeping it in `paused`. The
## detour's leaf is a copy of it otherwise, so what is read of the order (its path, labels, since
## when, its walk) reads on.
func _pause(params: Dictionary) -> void:
	paused = behavior.task
	var leaf := RunningLeaf.new()
	for property in paused.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			leaf.set(property["name"], paused.get(property["name"]))
	leaf.primitive = &"entry"
	leaf.params = params
	behavior.task = leaf


## Hand the walk back to the order a detour paused, with what happened to the running leaf
## meanwhile (its flags and tactic clock). A paused ENTER starts afresh.
func _resume() -> void:
	var detour_leaf: RunningLeaf = behavior.task
	var leaf := paused
	paused = null
	leaf.resolved = detour_leaf.resolved
	leaf.resolve_reason = detour_leaf.resolve_reason
	leaf.tactic_timer = detour_leaf.tactic_timer
	# The order's cap runs from here: the entry took the time it took.
	leaf.commit_timer = host.tuning.decision.max_commit_time
	behavior.task = leaf
	pending = _runs_entry(leaf)
	var resumed: Primitive = leaf.module(behavior)
	resumed.resume()


## Whether the running entry is a join (LD24) whose order has ended (done: the room cleared by the
## rest of the stack) while the member is still on its way to the stack or in it, where its entry
## would never end on its own (LD25, D26): once per leaf.
func _join_over() -> bool:
	return (StackClaim.is_join(behavior.task.params)
			and not join_done
			and not behavior.orders.live()
			and doing() in [EntryState.Doing.APPROACHING, EntryState.Doing.STACKED])


## Whether `leaf` is the tactical entry.
func _runs_entry(leaf: RunningLeaf) -> bool:
	var asked: Primitive = leaf.module(behavior)
	return asked.runs_entry()


## The doorway the running detour goes through.
func _detour_opening() -> String:
	return str(behavior.task.params.get("opening", entry.state.opening))
