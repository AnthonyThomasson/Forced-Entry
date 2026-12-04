extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's fight, its part `fight`: the hostiles it knows this
## tick and the contact it fights (its body, its last-known spot, whether it was last seen inside),
## the rules an engage and a melee share (taking the fight up, where it is held, when it is asked
## again), and the combat read-out (`debug_combat`). Built once with its `Behavior`, it holds it (a
## node, so no reference cycle) for the running leaf, the body, the perception, the locomotion and
## `Combat`, which does the shooting.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The base of the primitive modules, which add their own keys to the combat read-out.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## Known hostile contacts this tick (nearest first), from perception.
var hostiles: Array = []
## Every contact the perception handed in this tick (`update_known`), hostile or not.
var known: Array = []
## Instance id of the contact being fought (0 = none).
var engage_id := 0
## That contact's body (excluded from line-of-fire rays).
var engage_node: Node2D
## That contact's last-KNOWN position (from memory).
var engage_pos := Vector2.ZERO
## Whether that contact was last seen inside the house.
var engage_inside := false
## The contact's last-known spot is where its confinement does not let it act (outside the house,
## the room it defends, its leash or the room its held stack is to enter): it holds its ground
## instead of chasing there.
var hold_ground := false
## The character was reloading last tick (for the status line and overlay).
var reloading := false


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## Read-only: the running combat / movement / interaction state as world-space data (Vector2s, not
## the JSON-safe digest), for the combat, territory and targets debug overlays. The NPC's body gives
## its aim point, Combat's `has_line_of_fire_to` (the shot's own rule) the fire line. A pure read —
## the line query only casts a ray.
func debug_combat() -> Dictionary:
	var task: RunningLeaf = behavior.task
	var character: Node = host.character
	var tuning: NpcTuning = host.tuning
	var combat: RefCounted = host.combat
	var engaged := engage_id != 0
	var in_range := false
	var fire_clear := false
	if engaged and character != null:
		in_range = character.global_position.distance_to(engage_pos) <= tuning.combat.shoot_range
		fire_clear = combat.has_line_of_fire_to(engage_node, engage_pos)
	var out := {
		"primitive": task.primitive,
		"style": &"",
		"engaged": engaged,
		"engage_pos": engage_pos,
		"engage_inside": engage_inside,
		"hold_ground": hold_ground,
		"in_range": in_range,
		"fire_clear": fire_clear,
		"shoot_range": tuning.combat.shoot_range,
		"punch_range": tuning.combat.punch_range,
		"combat_phase": "",
		"cover_timer": combat.cover_timer,
		"cover_time": tuning.combat.cover_time,
		"fire_timer": combat.fire_timer,
		"fire_cooldown": tuning.combat.fire_cooldown,
		"combat_dest": null,
		"aim_point": character.movement.aim_point if character != null else Vector2.ZERO,
		"reloading": reloading,
		"requested_point": task.params["point"] if task.params.has("point") else null,
		"point": (task.point as Variant) if task.params.has("point") else null,
		"arrived": task.arrived,
		"arrive_room": task.arrive_room(),
		"object_pos": null,
		"in_interaction": behavior.errand.in_interaction(),
		"interaction_timer": behavior.errand.interaction_timer(),
		"interaction_dwell": tuning.decision.interaction_dwell,
		"watch_pos": null,
		"reachable": host.loco.debug_state().get("reachable", true),
		"timers": { "commit": task.commit_timer, "tactic": task.tactic_timer },
	}
	# The keys only the running primitive fills.
	var leaf: Primitive = task.module(behavior)
	out.merge(leaf.readout.combat(), true)
	return out


## Whether a walk into room `into` is a walk into the shots (E9): the NPC was shot at from that
## room, whether it sees the shooter or not. Under fire it still goes in by entry, not straight
## through the doorway.
func into_the_shots(into: String) -> bool:
	return into != "" and host.perception.hearing.shots_from_room(into)


## Fight known contact `id`: capture its body and last-known position (no-op when it isn't known).
func engage(id: int) -> void:
	for c in hostiles:
		if c["id"] == id:
			engage_id = id
			engage_node = c["node"]
			engage_pos = c["pos"]
			engage_inside = c.get("inside", false)
			return


## Take up the fight an adopted engage or melee asks for. False when its target was lost while
## deciding: the leaf drops to hold and re-decides.
func adopt_fight() -> bool:
	var task: RunningLeaf = behavior.task
	if engage_id == 0:
		task.drop_to_hold()
		task.resolved = true
		return false
	host.combat.begin_fight()
	task.tactic_timer = host.tuning.decision.tactic_interval
	host.perception.note_engaged()  # Commit to the fight (refreshed by firing).
	return true


## Whether a fight at close quarters or in position wants its tactic asked again: every
## `tuning.decision.tactic_interval`, or when the engagement lapses.
func wants_decision() -> bool:
	return behavior.task.tactic_timer <= 0.0 or not host.perception.engaged_fresh()


## The gun ran dry mid-fight: the task is resolved, so the controller re-decides (the empty gun is
## in the snapshot now).
func on_dry() -> void:
	behavior.task.resolved = true


## Look at the contact being fought, where it was last seen (not its true position), and judge
## whether the fight is held where it is (`hold_ground`): its confinement does not let it act there.
func face_target() -> void:
	host.character.movement.aim_point = engage_pos
	hold_ground = not host.perception.confinement.allows(engage_pos)
