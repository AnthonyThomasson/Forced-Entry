extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's entries, its part `entries`: the entry guard (E9, E15:
## a walk into a room not cleared goes in by entry first, `docs/tactical-entry.md`, as a detour that
## `EntryRun` pauses the order for), the doorways it leaves alone, an ordered stack's way read
## before its claim (LD9), what the NPC sees for the entry, and the entry read-outs. The running
## entry's lifecycle is `entry_run.gd`'s. Built once with its `Behavior`, it holds it (a node, so no
## reference cycle) for the running leaf, the body, the perception, the locomotion and the run.

## The entry's state (what it is doing, `EntryState.Doing`).
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The throw part, whose `Stage` the throw in hand is read by.
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
## The orders part (whether an entry leaf is an ordered stack's, `Orders.ordered_entry`).
const Orders := preload("res://scenes/ai/behavior/behavior_orders.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## How far (px of walking) the entry debug view looks ahead along the walk for the next uncleared
## doorway.
const GUARD_PREVIEW_RANGE := 2000.0

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## Seconds the guard has been watching (sim time), for the re-arm of a given-up doorway.
var guard_clock := 0.0
## Doorway id -> `guard_clock` before which the guard leaves it alone.
var _guard_off := {}


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## Whether the running entry turned from quiet to a bang since the last call (E17, a late reason):
## true once.
func take_turned() -> bool:
	return behavior.task.primitive == &"entry" and behavior.entry_run.entry.take_turned()


## Re-adopt the running entry order as a bang entry under `path` and `labels` (an ENTER turned STUN
## ENTRY): the entry runs on where it is, only what it is called and its `bang` param change.
func adopt_bang(path: Array, labels: Array) -> void:
	var task: RunningLeaf = behavior.task
	task.path = path
	task.labels = labels
	task.params["bang"] = true


## Read-only: the running tactical entry (doorway, slot, side, phase, what the pie saw, the corner),
## or {} when the NPC isn't entering. See entry.gd `debug()`.
func debug() -> Dictionary:
	return behavior.entry_run.entry.debug() if behavior.task.primitive == &"entry" else {}


## Read-only, for the entry debug overlays: the running entry as world-space data (entry.gd
## `debug_view`, under `entry`; {} when none) and the entry guard's picture under `guard`: whether a
## detour is running and the order it paused (`resume_point`, `resume_label`), the doorways it is
## leaving alone (`rearm`: `{ opening, left }`), its `range`, the next uncleared doorway on the
## current walk (`ahead`: `{ opening, into, dist, pos }`, or {}), the rects of the rooms this NPC
## regards as cleared (`cleared_rooms`), and the doorway views its walks keep out of (`views`:
## `{ id, into, poly }`, with `round_views` true while the walk goes round them on the avoid map).
## Computed only when asked; nothing reads it back.
func debug_view() -> Dictionary:
	var task: RunningLeaf = behavior.task
	var perception: Node = host.perception
	var loco: Node = host.loco
	var paused: RunningLeaf = behavior.entry_run.paused
	var guard_view := {
		"detour": task.primitive == &"entry" and paused != null,
		"resume_point": paused.point if paused != null else Vector2.INF,
		"resume_label": " - ".join(paused.labels) if paused != null else "",
		"rearm": [],
		"range": host.tuning.entry_guard.reach,
		"ahead": {},
		"cleared_rooms": [],
		"views": [],
		"round_views": loco.debug_state().get("way", "") == "doors",
	}
	for id in _guard_off:
		var left: float = float(_guard_off[id]) - guard_clock
		if left > 0.0:
			guard_view["rearm"].append({ "opening": id, "left": left })
	if perception != null:
		guard_view["views"] = perception.views.avoided()
		for r in behavior.rooms:
			if perception.entry.is_cleared(str(r["key"])):
				guard_view["cleared_rooms"].append(r["rect"])
		var walk: Dictionary = loco.path_ahead() if task.primitive != &"entry" else {}
		if not walk.is_empty():
			var gate: Dictionary = perception.views.threshold_ahead(
				walk["path"], walk["index"], GUARD_PREVIEW_RANGE,
			)
			if not gate.is_empty():
				var geo: Dictionary = perception.entry.geometry(gate["opening"], gate["into"])
				if not geo.is_empty():
					gate["pos"] = geo["pos"]
					guard_view["ahead"] = gate
	var entry: Dictionary = (behavior.entry_run.entry.debug_view() if task.primitive == &"entry"
			else {})
	return { "entry": entry, "guard": guard_view }


## The entry steps to radio since the last call (claims in `StackClaim`'s fields), with the
## doorway, the room it leads into, slot and side they are about; the controller posts them as
## callouts.
func take_calls() -> Array:
	var out: Array = []
	var entry: RefCounted = behavior.entry_run.entry
	for c in entry.take_calls():
		c.merge({
			"opening": entry.state.opening,
			"into": entry.state.into,
			"slot": entry.state.member.slot,
			"side": entry.state.member.side,
		})
		out.append(c)
	return out


## Whether the entry guard applies to `leaf` for a doorway into room `into`: a walk (move / engage /
## interact, or a throw from a throw spot) that is not a retreat, while the NPC is not under fire,
## or, under fire, into the room the shots came from (`fight.into_the_shots`).
func guards(leaf: Dictionary, into: String) -> bool:
	var params: Dictionary = leaf.get("params", {})
	var prim: StringName = leaf.get("primitive", &"hold")
	var walks: bool = (prim in [&"move", &"engage", &"interact", &"defend", &"ambush"]
			or (prim == &"throw" and bool(params.get("walk", false))))
	return (host.tuning.entry_guard.enabled
			and walks
			and bool(params.get("entry_guard", true))
			and (not host.perception.under_fire() or behavior.fight.into_the_shots(into)))


## Whether the walk the running primitive is on keeps out of the doorway views (E18): the walks the
## entry guard covers, so a move, an engage or an interact that is not a retreat, a throw's walk to
## its throw spot, and an entry's approach to its stack (its other walks, the pie and the crossing,
## are the entry's own), while the NPC is not under fire. Not an evade. An ordered stack's walk does
## whatever `tuning.entry.enabled` says (D4).
func keeps_out_of_views() -> bool:
	var task: RunningLeaf = behavior.task
	var perception: Node = host.perception
	if (not host.tuning.entry_guard.enabled
			or not (host.tuning.entry.enabled or behavior.orders.ordered_stack())
			or not behavior.grenades.evade.is_empty()
			or perception.under_fire()):
		return false
	if task.primitive == &"entry":
		return behavior.entry_run.doing() == EntryState.Doing.APPROACHING
	if task.primitive == &"throw":
		return host.combat.throw.stage == Throw.Stage.WALK
	return (task.primitive in [&"move", &"engage", &"interact", &"defend", &"ambush"]
			and bool(task.params.get("entry_guard", true)))


## An ordered stack's way to its doorway (D4, LD9), read before the member's claim goes out: its
## entry has begun (its slot, its side and the approach's waypoints are worked out) and holds its
## claim back (`Entry.hold_claim_back`) while the whole walk to the slot, leg by leg as the approach
## walks it (`AgentPerception.views.walk_route`: out of the room being entered and its doorway's
## view), is read for a threshold into a room not cleared (`views.threshold_ahead`; the room being
## entered and the doorway it stacks at left out), and, with no other recipient coming to the
## doorway, a doorway view it would cross (E15, `views.passing_ahead`; not one of the room being
## entered, which the stack clears). The first is gone through by entry first, as a detour
## (`EntryRun.detour`): the entry is dropped unheard, so no claim was made and none is given up; the
## order's entry starts afresh once the detour is over, and reads the way again. True while it is
## detouring or waits (`EntryRun.wait_for_map`) for a map round the views to be baked; false when
## the way is clear and the claim is due.
func detour_first(delta: float) -> bool:
	var perception: Node = host.perception
	if not host.tuning.entry_guard.enabled or perception.under_fire():
		return false
	var opening: String = behavior.entry_run.entry.state.opening
	var into: String = behavior.entry_run.entry.state.into
	var entering := "%s>%s" % [opening, into]
	var path := PackedVector2Array()
	var from := Vector2.INF
	var baking := false
	for p: Vector2 in behavior.entry_run.entry.approach_points():
		var leg: Dictionary = perception.views.walk_route(p, entering, from)
		baking = baking or bool(leg["pending"])
		path.append_array(leg["path"])
		from = p
	if behavior.entry_run.wait_for_map(delta, baking):
		return true
	var gate := _other_threshold(path, 0, INF)
	if not _recipients_coming():
		var passing: Dictionary = perception.views.passing_ahead(path, 0, INF)
		if (not passing.is_empty()
				and passing["opening"] != opening
				and str(passing["into"]) != into
				and (gate.is_empty() or float(passing["dist"]) < float(gate["dist"]))
				and float(_guard_off.get(passing["opening"], -1.0)) <= guard_clock
				and perception.entry.stack(passing["opening"]).team.is_empty()):
			passing["secure"] = true
			gate = passing
	if gate.is_empty():
		return false
	behavior.entry_run.drop_unheard()
	behavior.entry_run.detour(gate)
	return true


## The threshold into a room not cleared on `path` (from `index`, within `reach` of walking,
## `threshold_ahead`), or {}: not the doorway the entry stacks at, a doorway into the room it
## enters, or one the guard leaves alone for now (`_guard_off`).
func _other_threshold(path: PackedVector2Array, index: int, reach: float) -> Dictionary:
	var gate: Dictionary = host.perception.views.threshold_ahead(path, index, reach)
	if gate.is_empty():
		return gate
	var state: RefCounted = behavior.entry_run.entry.state
	if (gate["opening"] == state.opening
			or str(gate["into"]) == state.into
			or float(_guard_off.get(gate["opening"], -1.0)) > guard_clock):
		return {}
	return gate


## Whether the order the pending entry stacks under names another living member: a team is coming to
## the doorway, so nobody leaves the way to it to cover a doorway on the way (E15, as for a stack
## others claim).
func _recipients_coming() -> bool:
	var held: Dictionary = host.perception.orders.current()
	if str(held.get("id", "")) != str(behavior.task.params.get("order_id", "")):
		return false
	var character: Node = host.character
	return (held.get("to", []) as Array).any(
		func(m):
			return (is_instance_valid(m) and m != character
					and not ("health" in m and m.health.is_dead)),
	)


## Whether a hostile stands in view for the entry's purposes (E14): the threat holding the NPC's
## eyes is seen now, or was a moment ago (`tuning.watch.lost_gaze` s), and there is a line of fire
## to it from here, so it can be engaged from outside. A hostile remembered from longer ago, or one
## seen but behind a wall or out of range (nothing to engage it with from outside), does not hold an
## entry outside.
func hostile_in_view() -> bool:
	return (not host.watch.threat.is_empty()
			and (bool(host.watch.threat["visible"])
					or float(host.watch.threat["age"]) <= host.tuning.watch.lost_gaze)
			and host.combat.has_line_of_fire(host.watch.threat))


## A detour's entry (`state`) is over: a doorway whose room is still not cleared (the entry did not
## get to the end) is left alone for `tuning.entry_guard.rearm` s, and one it secured in passing
## for longer.
func detour_over(state: RefCounted) -> void:
	if state.secured:
		# Secured in passing: not again for a while.
		_guard_off[state.opening] = guard_clock + host.tuning.entry_guard.secure_time
	elif not host.perception.entry.is_cleared(state.into):
		rearm(state.opening)


## Leave doorway `opening`, whose entry was given up, alone for `tuning.entry_guard.rearm` s.
func rearm(opening: String) -> void:
	_guard_off[opening] = guard_clock + host.tuning.entry_guard.rearm


## The entry guard (E9): a walk that is about to cross into a room that is not cleared goes in by
## tactical entry, whatever order it came from (a search or explore, a lead, a closing-in, the way
## to an object or to a throw spot, the front entrance). It reads the walk the nav agent was just
## given rather than the leaf's destination, so a path through an intermediate room, a reposition in
## a fight and the way to a doorway itself are all covered. Exempt: a retreat
## (`tuning.entry_guard.enabled: false` on its node), an NPC under fire (but for a walk into the
## room the shots came from, `fight.into_the_shots`), an entry already running, anything that is
## not walking, and a walk into the room a held stack's member keeps out of (its confinement's
## `keep_out`, D38).
func guard() -> void:
	var perception: Node = host.perception
	if behavior.task.primitive == &"entry":
		_guard_running()
		return
	if not _walk_guarded():
		return
	var walk: Dictionary = host.loco.path_ahead()
	if walk.is_empty():
		return
	var gate: Dictionary = perception.views.threshold_ahead(
		walk["path"], walk["index"], host.tuning.entry_guard.reach,
	)
	if not perception.under_fire():
		var passing := _passing_gate(walk, gate)
		if not passing.is_empty():
			gate = passing
	elif gate.is_empty() or not behavior.fight.into_the_shots(str(gate["into"])):
		# Under fire: no time to stack or to secure what it passes, but for a walk into the room the
		# shots came from.
		return
	if gate.is_empty() or float(_guard_off.get(gate["opening"], -1.0)) > guard_clock:
		return
	if str(gate["into"]) == perception.confinement.keep_out:
		# A held stack's member fights on the stack's side (D38): a walk up to the doorway, to fire
		# through it, stops there, and no entry takes it into the room it is held to enter.
		return
	behavior.entry_run.detour(gate)


## The entry guard over a running entry: a detour's entry shot at before it crossed is given up (but
## into the shots it stacks), and an ENTER order's own approach is guarded (`_guard_approach`).
func _guard_running() -> void:
	var run: RefCounted = behavior.entry_run
	if (run.paused != null
			and not run.entry.committed()
			and host.perception.under_fire()
			and not behavior.fight.into_the_shots(run.entry.state.into)):
		# Shot at before it crossed: no time to stack. (Once crossing it finishes the crossing; into
		# the shots it stacks.)
		run.cancel_detour()
	elif (run.paused == null
			and not run.pending
			and run.doing() == EntryState.Doing.APPROACHING):
		_guard_approach()


## Whether the running primitive (not an entry) is on a walk the entry guard covers this tick: the
## guard on, the NPC stepping, a move, defend or ambush not yet arrived, an engage, an interaction
## or a throw's walk to its throw spot, and not a retreat (`tuning.entry_guard.enabled: false`).
func _walk_guarded() -> bool:
	var task: RunningLeaf = behavior.task
	var perception: Node = host.perception
	if (not host.tuning.entry_guard.enabled
			or perception == null
			or not host.tuning.entry.enabled):
		return false
	match task.primitive:
		&"move", &"defend", &"ambush":
			if task.arrived:
				return false  # Holding at the destination, or covering the room by sight.
		&"engage", &"interact":
			pass
		&"throw":
			if host.combat.throw.stage != Throw.Stage.WALK:
				return false  # Throwing where it stands: no walk to guard.
		_:
			return false
	return not ((host.character.movement.move_input as Vector2).length() < 0.1
			or not bool(task.params.get("entry_guard", true)))


## An ENTER order's own walk to its stack (E15): a doorway it goes past on the way (in a corridor,
## not the one it is stacking at) is secured first like any other walk's. The entry pauses (it told
## the stack it gave its claim up and starts again afterwards). Not for a member heading for a stack
## that others have claimed, or that its order names others for: the team goes to its door as one,
## and a member that left it to cover a door on the way would leave the point to go in alone. (An
## ordered stack reads its whole way for both before it claims, `detour_first`; this catches what
## comes up on the walk.) An ordered stack's walk (`docs/leadership.md` LD9, D4), whatever
## `tuning.entry.enabled` says, also goes into a room that is not cleared on its way by entry first,
## as any walk does (E9), team or none, and its entry starts afresh after it.
func _guard_approach() -> void:
	var perception: Node = host.perception
	var ordered := Orders.ordered_entry(behavior.task.params)
	if (not host.tuning.entry_guard.enabled
			or not (host.tuning.entry.enabled or ordered)
			or (host.character.movement.move_input as Vector2).length() < 0.1
			or perception.under_fire()):
		return
	var walk: Dictionary = host.loco.path_ahead()
	if walk.is_empty():
		return
	var gate := {}
	if ordered:
		gate = _other_threshold(walk["path"], walk["index"], host.tuning.entry_guard.reach)
	var state: RefCounted = behavior.entry_run.entry.state
	var stacked: RefCounted = perception.entry.stack(state.opening)
	var team_coming: bool = (not stacked.team.is_empty()
			or (ordered and _recipients_coming()))
	var passing := {} if team_coming else _passing_gate(walk, gate)
	if (not passing.is_empty()
			and passing["opening"] != state.opening
			and str(passing["into"]) != state.into):
		gate = passing
	if gate.is_empty():
		return
	behavior.entry_run.detour(gate)


## The doorway the walk goes past before it reaches `gate` (the doorway it crosses, {} for none), as
## a gate to secure (E15), or {}: one in a room not cleared, nearer along the walk than the
## crossing, that no teammate is working (an ally on its radio is entering it) and that was not just
## secured or given up.
func _passing_gate(walk: Dictionary, gate: Dictionary) -> Dictionary:
	var perception: Node = host.perception
	var passing: Dictionary = perception.views.passing_ahead(
		walk["path"], walk["index"], host.tuning.entry_guard.reach,
	)
	if (passing.is_empty()
			or (not gate.is_empty() and float(passing["dist"]) >= float(gate["dist"]))):
		return {}
	if (float(_guard_off.get(passing["opening"], -1.0)) > guard_clock
			or not perception.entry.stack(passing["opening"]).team.is_empty()):
		return {}
	passing["secure"] = true
	return passing
