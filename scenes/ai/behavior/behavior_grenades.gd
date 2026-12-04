extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's grenades, its part `grenades`: the `throw` primitive
## (the GRENADE tactic, `docs/grenades.md` G17: the walk to the throw spot, the throw, its radio
## call, the wait for the burst) and the evade reflex (G16: the plan to get clear of a live grenade,
## carried out over every primitive), with their read-outs and the blind roll (G15). Built once with
## its `Behavior`, it holds it (a node, so no reference cycle) for the running leaf, the body, the
## perception, the locomotion and `Combat`, whose throw part throws.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The throw part, whose `Stage` the throw in hand is read by.
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
## The base of the primitive modules, which say how each stands to a grenade.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## Seconds past a grenade's fuse that the thrower waits for the burst before it gives up waiting.
const THROW_WAIT_MARGIN := 1.0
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
## The grenade being thrown (`throw` leaf): &"frag" / &"stun".
var _throw_kind: StringName = &""
## Where it is thrown to.
var _throw_spot := Vector2.ZERO
## Throws to radio since the last `take_throw_calls()`: { kind, point }.
var _throw_calls: Array = []
## Seconds left waiting out the grenade's fuse once it has left the hand (-1: not thrown yet).
var throw_wait := -1.0
## The grenade thrown has been seen in the world (it is its own, always known): the wait ends when
## it is gone.
var _throw_seen := false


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


## Where a throw stands: walking to its throw spot, throwing, or waiting for the grenade to go off.
func throw_progress() -> String:
	if host.combat.throw.stage == Throw.Stage.WALK:
		return "walking to the throw spot"
	return "throwing it" if throw_wait < 0.0 else "waiting for it to go off"


## Start the throw order in `task.params` afresh: with a throw spot (`walk`), from the walk to it (a
## throw resumed after a detour's entry, whose bang may have used the throwing hands, starts here
## too).
func begin_throw_order() -> void:
	var task: RunningLeaf = behavior.task
	_throw_kind = task.params.get("kind", &"")
	_throw_spot = task.params.get("point", Vector2.ZERO)
	_throw_seen = false
	throw_wait = -1.0
	var from: Vector2 = (task.params.get("from", Vector2.INF)
			if task.params.get("walk", false)
			else Vector2.INF)
	host.combat.throw.begin(
		int(task.params.get("slot", -1)),
		_throw_spot,
		host.perception.grenades.reach(_throw_kind),
		Vector2.INF if from == Vector2.INF else host.loco.reachable(from),
	)


## A throw order not yet in its wind-up whose target the NPC no longer knows of at all, neither as a
## contact nor as lost (it died, or was forgotten): there is nobody left on its spot, so the throw
## ends and the NPC re-decides (G17).
func throw_target_gone() -> bool:
	var task: RunningLeaf = behavior.task
	var leaf: Primitive = task.module(behavior)
	var id: int = leaf.offered_target(task.params)
	if id == 0 or host.combat.throw.stage in [Throw.Stage.WINDUP, Throw.Stage.AWAY]:
		return false
	return (not behavior.fight.hostiles.any(func(c): return c["id"] == id)
			and throw_target() == 0)


## Throw (docs/grenades.md G17): with a throw spot (`params.walk`), walk there first, the gun in
## hand and the watch stage on a threat; then take the grenade in hand, aim at the spot and throw it
## (`Combat`'s `throw.step`), radio it as it leaves the hand, then stand with the gun back in hand
## until the grenade has gone off. The evade reflex carries the thrower off if the burst reaches it
## (it replaces this order); one the burst does not reach has nothing more to do. Then the NPC
## re-decides. A throw that cannot be made (the lob is blocked now, none left, the hand never free)
## is given up at once and the NPC re-decides. A thrower that has drifted a few px out of range
## since the spot was offered closes in on it (`Combat`'s `throw.step`) instead; once the wind-up
## has begun the throw is committed, standing where it is.
func apply_throw(delta: float) -> void:
	var character: Node = host.character
	var perception: Node = host.perception
	var combat: RefCounted = host.combat
	if combat.throw.stage != Throw.Stage.AWAY:
		var blocked: bool = (combat.throw.stage == Throw.Stage.AIM
				and not perception.grenades.throw_clear(character.global_position, _throw_spot))
		if blocked or combat.throw.step(delta) == &"failed":
			end_throw()
		return
	character.movement.move_input = Vector2.ZERO
	if throw_wait < 0.0:
		end_throw()
		return
	throw_wait -= delta
	var live: bool = perception.grenades.known().any(func(g): return g["source"] == &"own")
	_throw_seen = _throw_seen or live
	if (_throw_seen and not live) or throw_wait <= 0.0:
		end_throw()


## Called every tick before the evade reflex is handed its plan: the running primitive notes a
## grenade it has just thrown, for the radio (`poll_release`, `poll_entry_throw`). This has to come
## first: a grenade just thrown is a live one the thrower may be inside the zone of, and the evade
## replaces the order the same tick.
func poll_throw() -> void:
	var leaf: Primitive = behavior.task.module(behavior)
	leaf.poll_throw()


## Whether the grenade a `throw` order throws has left the hand (the end of the wind-up): then it is
## radioed, and the wait for the burst begins.
func poll_release() -> void:
	if host.combat.throw.released():
		_throw_calls.append({ "kind": _throw_kind, "point": _throw_spot })
		throw_wait = host.perception.grenades.fuse(_throw_kind) + THROW_WAIT_MARGIN


## A frag entry's thrower (LD14) radios its frag the same way, the tick after it left the hand
## (`Entry.take_thrown`).
func poll_entry_throw() -> void:
	var thrown: Dictionary = behavior.entry_run.entry.take_thrown()
	if not thrown.is_empty():
		_throw_calls.append(thrown)  # A frag entry's frag (LD14), radioed as any thrown frag.


## The throw is over (the burst, or it could not be made): the NPC re-decides.
func end_throw() -> void:
	var task: RunningLeaf = behavior.task
	host.combat.throw.end()
	task.drop_to_hold()
	throw_wait = -1.0
	task.resolved = true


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


## `throw_plan` of the running `throw` order.
func planned_throw() -> Dictionary:
	var task: RunningLeaf = behavior.task
	var character: Node = host.character
	var combat: RefCounted = host.combat
	if combat.throw.stage == Throw.Stage.AWAY:
		return {}
	var from: Vector2 = (task.params.get("from", character.global_position)
			if combat.throw.stage == Throw.Stage.WALK
			else character.global_position)
	return {
		"from": from,
		"to": _throw_spot,
		"kind": _throw_kind,
		"radius": float(task.params.get("radius", 0.0)),
	}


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
		behavior.errand.target_obj = null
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
		behavior.errand.in_interaction = false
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
