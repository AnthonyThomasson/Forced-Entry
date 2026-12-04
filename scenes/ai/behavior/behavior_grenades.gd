extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's grenades, its part `grenades`: what grenades ask of it
## over any one primitive. The evade reflex (`docs/grenades.md` G16: the plan to get clear of a live
## grenade, carried out over every primitive), the throws to radio, the target a throw order keeps
## (G17), the blind roll (G15) and their read-outs. Built once with its `Behavior`, it holds it (a
## node, so no reference cycle) for the running leaf, the body, the perception, the locomotion and
## `Combat`.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The base of the primitive modules, which say how each stands to a grenade.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## How close (px) an evade walks into its safe spot: the spot is out of the burst's line with only a
## little room to spare either side of it, so a body that stops the agent's usual stride short of it
## can still be in the line (`AgentThrow`).
const EVADE_REACH := 6.0

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## The plan to get clear of a live grenade being carried out ({} = none); see `set_evade`.
var evade := {}
## The evade reached its safe spot.
var _evade_arrived := false
## Throws to radio since the last `take_throw_calls()`: { kind, point }.
var _throw_calls: Array = []


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## The hostile a running throw order was offered on (its `target_id`), also while an entry detour
## has paused it, while the perception still holds it as lost (aged out of the contacts, not dead:
## `contacts.lost_hostiles()` drops the dead); 0 for none. The throw is aimed at that hostile's
## last-known spot and keeps it when the contact ages out on the way (G17).
func throw_target() -> int:
	var perception: Node = host.perception
	var now: RunningLeaf = behavior.entry_run.order_task()
	var leaf: Primitive = now.module(behavior)
	var id: int = leaf.offered_target(now.params)
	if (id == 0
			or perception == null
			or not perception.contacts.lost_hostiles().any(func(c): return c["id"] == id)):
		return 0
	return id


## Called every tick before the evade reflex is handed its plan: the running primitive notes a
## grenade it has just thrown, for the radio (its `poll_throw`, `note_thrown`). This has to come
## first: a grenade just thrown is a live one the thrower may be inside the zone of, and the evade
## replaces the order the same tick.
func poll_throw() -> void:
	var leaf: Primitive = behavior.task.module(behavior)
	leaf.poll_throw()


## Note a grenade just thrown (`{ kind, point }`), to radio.
func note_thrown(thrown: Dictionary) -> void:
	_throw_calls.append(thrown)


## The throws to radio since the last call, `{ kind, point }`: the controller posts each as a
## `frag_out` / `bang_out` callout.
func take_throw_calls() -> Array:
	var out := _throw_calls
	_throw_calls = []
	return out


## Read-only: the throw the NPC is about to make, `{ from, to, kind, radius }` (empty once it has
## left the hand, or when the NPC is not throwing), for the grenade overlay.
func throw_plan() -> Dictionary:
	var leaf: Primitive = behavior.task.module(behavior)
	return leaf.readout.throw_plan()


## Whether the NPC is running from, or holding out of the way of, a live grenade.
func evading() -> bool:
	return not evade.is_empty()


## The safe spot the evade runs to (`Vector2.INF` when none: not evading, or no spot to reach in
## time).
func evade_spot() -> Vector2:
	return evade.get("spot", Vector2.INF)


## Whether the NPC fires blind while this blinding lasts (`docs/grenades.md` G15): the controller's
## roll, handed in the tick it goes blind. False: it holds its fire (no gun round, no burst carried
## on) until it can see.
func set_blind_fire(on: bool) -> void:
	host.combat.blind_fire = on


## Take the perception's plan to get clear of a live grenade (`{}`: nothing threatens the NPC),
## every tick. It takes priority over every primitive, committed or not: the order running is given
## up (an entry in progress too, the stack is told) and the NPC runs for the plan's spot. The plan
## stands while the grenade lives, so the NPC holds its spot to the burst; when the plan ends the
## NPC re-decides. One wait: the NPC's own grenade in the wind-up cannot be called back and leaves
## the hand at most a wind-up (0.3 s) later, toward where it is aimed; turning away for the evade
## meanwhile would throw it the wrong way. The evade starts the tick it leaves the hand
## (`poll_throw` runs first).
func set_evade(plan: Dictionary) -> void:
	var task: RunningLeaf = behavior.task
	if plan.is_empty():
		if not evade.is_empty():
			evade = {}
			task.resolved = true
		return
	var leaf: Primitive = task.module(behavior)
	if evade.is_empty() and leaf.defers_evade(plan):
		# Its own grenade about to leave the hand, or the burst of its stack's bang, which it holds
		# for already.
		return
	if evade.is_empty():
		behavior.entry_run.interrupt(&"evade")
		_evade_arrived = false
		task.drop_to_hold()
		task.params = {}
		task.path = ["evade"]
		task.labels = ["EVADE", "a live %s grenade" % plan.get("kind", "")]
		task.leaf_ms = GameClock.msec()
	elif (plan["spot"] as Vector2) != (evade["spot"] as Vector2):
		_evade_arrived = false  # A new spot (the grenade moved): run to that one.
	evade = plan


## Whether the evade crouches the NPC: it is behind cover that shields a crouched body only, or it
## is caught in the open by a frag with no way out (a smaller target, at least).
func evade_crouches() -> bool:
	if evade_spot() == Vector2.INF:
		return evade.get("kind") == &"frag"
	return _evade_arrived and bool(evade.get("crouch", false))


## Carry the evade out: run to the spot (its back to the grenade, looking away from it all the way),
## then hold it, crouched when the spot is cover. With no spot to reach in time it stays and turns
## its back (a stun's flash then blinds it for the back-turned share only). Safe first, then the
## fight: at its spot (a frag's or a stun's), or caught by a frag with no spot (crouched, its facing
## no help against the blast), a threat the watch stage picks takes its eyes and gun from its back
## to the grenade (`Watch.fight_threat`); caught by a stun with no spot, it keeps its back turned to
## the bang.
func apply_evade(delta: float) -> void:
	var character: Node = host.character
	var loco: Node = host.loco
	if character.use.is_busy():
		# Up off the chair: a grenade outranks what it was doing, whoever started it.
		character.use.end_interaction()
		behavior.errand.leave_interaction()
	host.watch.threat = {}
	host.watch.gaze = "evade"
	var spot: Vector2 = evade_spot()
	var here: Vector2 = character.global_position
	var away: Vector2 = here - (evade["point"] as Vector2)
	away = away.normalized() if away.length() > 1.0 else -(character.facing as Vector2)
	var running := false
	if spot != Vector2.INF:
		if not _evade_arrived:
			_evade_arrived = loco.reached(spot, EVADE_REACH)
		if not _evade_arrived:
			loco.move_to(spot, EVADE_REACH)
			running = _evade_runs()
	if spot == Vector2.INF or _evade_arrived:
		character.movement.move_input = Vector2.ZERO
	# Its back to the burst all the way, running or holding: a flash blinds the face.
	character.movement.aim_point = here + away * 100.0
	if _evade_arrived or (spot == Vector2.INF and evade.get("kind") == &"frag"):
		host.watch.fight_threat(behavior)  # Safe as it can be: a threat in sight is fought.
	character.movement.run_input = running
	behavior.entries.guard_clock += delta
	behavior.gait.apply_posture(delta)
	behavior.gait.running = character.movement.is_running()
	behavior.gait.posture = character.posture.stance()
	behavior.fight.reloading = character.weapon.ammo.is_reloading()


## Whether the evade runs to its spot: running is on and a run can go on or start (stamina
## `tuning.pace.run_start_fraction`).
func _evade_runs() -> bool:
	var movement: CharacterMovement = host.character.movement
	return (host.tuning.pace.run_enabled
			and (movement.is_running()
					or movement.stamina_fraction() >= host.tuning.pace.run_start_fraction))
