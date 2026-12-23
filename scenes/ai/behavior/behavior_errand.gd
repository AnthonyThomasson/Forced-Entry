extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's errands, its part `errand`: what walks and uses share.
## Room coverage by sight (`coverage`), what a walk accounts for (`set_up_walk`), where a walker
## looks (`aim_move`), the interaction in hand, which outlives its leaf (`interaction`,
## `service_interaction`), and their read-outs. Built once with its `Behavior`, it holds it (a node,
## so no reference cycle) for the running leaf, the body, the perception and the locomotion.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The base of the primitive modules, which say what a walk of theirs accounts for.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## The `interact` module, which holds the interaction it started.
const Interact := preload("res://scenes/ai/behavior/primitives/interact.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
## How near (px) a contact out of sight must have been last seen for a walk to check that it is
## still there (`_walk_bodies`).
const WALK_BODY_RANGE := 450.0

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## Room coverage by sight for a search move; see search_coverage.gd.
var coverage: RefCounted
## The `interact` module that last started an interaction (null: none yet): it holds the interaction
## in hand, whatever leaf runs by now.
var interaction: Interact


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## Read-only: the running search-coverage state, for the search debug overlay. `active` is true only
## while a `look_around` move is actually covering a room (arrived, not yet resolved); `points` are
## all the room's sample points, `unseen` the ones still to be seen, `target` the one being looked
## at now.
func debug_coverage() -> Dictionary:
	var out: Dictionary = coverage.debug()
	var leaf: Primitive = behavior.task.module(behavior)
	out["active"] = leaf.readout.covering()
	return out


## The characters a walk accounts for: every contact the NPC knows of (a civilian is never one: the
## NPC walks on and shoulders past it), less one out of sight whose last-known spot, near enough to
## matter (`WALK_BODY_RANGE`), it can see now with nobody on it (it has moved on unseen).
func _walk_bodies() -> Array:
	var here: Vector2 = host.character.global_position
	var bodies: Array = behavior.fight.known
	var spots: Array = []
	for c in bodies:
		if not c["visible"] and (c["pos"] as Vector2).distance_to(here) <= WALK_BODY_RANGE:
			spots.append(c["pos"])
	if spots.is_empty():
		return bodies
	var empty: Array = host.perception.sight.visible_points(spots)
	if empty.is_empty():
		return bodies
	return bodies.filter(func(c): return c["visible"] or not empty.has(c["pos"]))


## Advance the interaction in hand (the `interact` module's `service`): true while the NPC is STILL
## interacting (the controller should do nothing more this tick).
func service_interaction(delta: float, force: bool) -> bool:
	return interaction != null and interaction.service(delta, force)


## Whether the NPC is committed to an object interaction.
func in_interaction() -> bool:
	return interaction != null and interaction.in_interaction


## Seconds left before the interaction in hand ends (the last one's, once over).
func interaction_timer() -> float:
	return interaction.interaction_timer if interaction != null else 0.0


## The interaction in hand is over without a word to its module (an evade got the NPC up).
func leave_interaction() -> void:
	if interaction != null:
		interaction.in_interaction = false


## The investigation lead the running move has reached (its `lead` param), or "" — so the controller
## can tell perception it was checked.
func reached_lead() -> String:
	var leaf: Primitive = behavior.task.module(behavior)
	return leaf.readout.reached_lead()


## Tell the locomotion what this tick's walk accounts for: the bodies it knows of, the one a melee
## closes on, and whether it keeps out of the doorway views (and the room an entry goes into, or the
## one a held stack is to enter).
func set_up_walk(delta: float) -> void:
	var task: RunningLeaf = behavior.task
	var loco: Node = host.loco
	loco.stall.sample(delta)  # Observation only (stuck overlay); never alters the tick.
	# Every walk accounts for the characters the NPC knows of, and only those.
	loco.crowd.bodies = _walk_bodies()
	# A walk that goes straight at a body (a melee's, at its target) takes no way round it.
	var leaf: Primitive = task.module(behavior)
	loco.crowd.ignore_id = leaf.ignored_body()
	host.perception.views.ordered = behavior.orders.ordered_stack()
	loco.doors.avoid_doors = behavior.entries.keeps_out_of_views()
	var held_room := _held_room()
	var held: SquadOrder = host.perception.orders.current()
	loco.doors.keep_out_of(
		held.opening() if held_room != "" and held != null else "",
		held_room,
	)
	loco.doors.avoid_entering = leaf.guard.avoid_entering()


## The room of the held stack the walk keeps out of ("" for none), at the live order's doorway: a
## member of a stack held for its leader's go stays on the stack's side of the doorway (D38, the
## room its confinement keeps it out of, `keep_out`), so any walk of it (its fight's: an engage's
## reposition, a retreat, under fire too; its order's way to its slot) whose plain way goes into
## that room goes round it, and none goes round a body by a way into it (`Locomotion`'s
## `doors.keep_out_of`), however long the way round (D4). Not an evade.
func _held_room() -> String:
	if not behavior.grenades.evade.is_empty():
		return ""
	return host.perception.confinement.keep_out


## Where a moving NPC looks when no threat has its eyes (`Watch.apply` puts one there): its target,
## the nearest known threat, the destination, or (default) a few paces down its path, so its view
## cone sweeps the way it is going.
func aim_move() -> void:
	var task: RunningLeaf = behavior.task
	var character: Node = host.character
	match task.params.get("aim", &"travel"):
		&"target":
			if behavior.fight.engage_id != 0:
				character.movement.aim_point = behavior.fight.engage_pos
				return
		&"threat":
			if not behavior.fight.hostiles.is_empty():
				character.movement.aim_point = behavior.fight.hostiles[0]["pos"]
				return
		&"point":
			character.movement.aim_point = task.point
			return
	var ahead: Vector2 = host.watch.travel_point()
	if ahead != Vector2.INF:
		character.movement.aim_point = ahead
	elif character.movement.move_input != Vector2.ZERO:
		var walk: Vector2 = character.movement.move_input
		character.movement.aim_point = character.global_position + walk * 100.0
