extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `throw` primitive's module: the GRENADE tactic (G17), from the walk
## to the throw spot to the wait for the burst. `Combat`'s throw part throws; the radio queue and
## the target a throw order keeps are the grenades part's (`behavior_grenades.gd`).

## The throw part, whose `Stage` the throw in hand is read by.
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
## Seconds past a grenade's fuse that the thrower waits for the burst before it gives up waiting.
const THROW_WAIT_MARGIN := 1.0

## The grenade being thrown: &"frag" / &"stun".
var _kind: StringName = &""
## Where it is thrown to.
var _spot := Vector2.ZERO
## Seconds left waiting out the grenade's fuse once it has left the hand (-1: not thrown yet).
var _wait := -1.0
## The grenade thrown has been seen in the world (it is its own, always known): the wait ends when
## it is gone.
var _seen := false


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)
	readout = Readout.new(npc_behavior, self)


## Start the throw order.
func begin() -> bool:
	_start()
	return true


## Throw (docs/grenades.md G17): with a throw spot (`params.walk`), walk there first, the gun in
## hand and the watch stage on a threat; then take the grenade in hand, aim at the spot and throw it
## (`Combat`'s `throw.step`), radio it as it leaves the hand, then stand with the gun back in hand
## until the grenade has gone off. The evade reflex carries the thrower off if the burst reaches it
## (it replaces this order); one the burst does not reach has nothing more to do. Then the NPC
## re-decides. A throw that cannot be made (the lob is blocked now, none left, the hand never free)
## is given up at once and the NPC re-decides. A thrower that has drifted a few px out of range
## since the spot was offered closes in on it (`Combat`'s `throw.step`) instead; once the wind-up
## has begun the throw is committed, standing where it is.
func step(delta: float) -> void:
	var character: Node = host.character
	var combat: RefCounted = host.combat
	if combat.throw.stage != Throw.Stage.AWAY:
		var blocked: bool = (combat.throw.stage == Throw.Stage.AIM
				and not host.perception.grenades.throw_clear(character.global_position, _spot))
		if blocked or combat.throw.step(delta) == &"failed":
			_end()
		return
	character.movement.move_input = Vector2.ZERO
	if _wait < 0.0:
		_end()
		return
	_wait -= delta
	var live: bool = host.perception.grenades.known().any(func(g): return g["source"] == &"own")
	_seen = _seen or live
	if (_seen and not live) or _wait <= 0.0:
		_end()


## The walk to the throw spot goes on from where a detour's entry left it.
func resume() -> void:
	_start()


## In progress as long as it runs.
func ongoing() -> bool:
	return true


## It holds until the throw is over or its safety cap runs out.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return behavior.task.commit_timer <= 0.0


## Its walk to the throw spot only.
func walking() -> bool:
	return host.combat.throw.stage == Throw.Stage.WALK


## Its walk to the throw spot.
func walk_pending() -> bool:
	return host.combat.throw.stage == Throw.Stage.WALK


## Still walking to its throw spot or closing on its spot (not once the wind-up has begun): given
## up, and the NPC re-decides.
func way_blocked() -> void:
	if host.combat.throw.stage in [Throw.Stage.WALK, Throw.Stage.AIM]:
		_end()
		behavior.task.resolve_reason = "way blocked"


## With its arm drawn back: a grenade cannot be called back.
func committed() -> bool:
	return host.combat.throw.stage == Throw.Stage.WINDUP


## Every stage: a grenade a frame late would look wrong.
func every_frame() -> bool:
	return true


## Walking to the throw spot, throwing, or waiting for the burst.
func progress() -> String:
	if host.combat.throw.stage == Throw.Stage.WALK:
		return "walking to the throw spot"
	return "throwing it" if _wait < 0.0 else "waiting for it to go off"


## The leaf's `target_id`.
func offered_target(params: Dictionary) -> int:
	return int(params.get("target_id", 0))


## A throw not yet in its wind-up whose target the NPC no longer knows of at all, neither as a
## contact nor as lost (it died, or was forgotten): there is nobody left on its spot, so the throw
## ends and the NPC re-decides (G17).
func give_up_lost_target() -> bool:
	var id := offered_target(behavior.task.params)
	if id == 0 or host.combat.throw.stage in [Throw.Stage.WINDUP, Throw.Stage.AWAY]:
		return false
	if (behavior.fight.hostiles.any(func(c): return c["id"] == id)
			or behavior.grenades.throw_target() != 0):
		return false
	_end()
	return true


## Whether its grenade has left the hand (the end of the wind-up): then it is radioed, and the wait
## for the burst begins.
func poll_throw() -> void:
	if host.combat.throw.released():
		behavior.grenades.note_thrown({ "kind": _kind, "point": _spot })
		_wait = host.perception.grenades.fuse(_kind) + THROW_WAIT_MARGIN


## Its own grenade is about to leave the hand, toward the spot: thrown first, then the run.
func defers_evade(_plan: Dictionary) -> bool:
	return host.combat.throw.stage == Throw.Stage.WINDUP


## The throw about to be made, `{ from, to, kind, radius }`; {} once it has left the hand.
func planned() -> Dictionary:
	var here: Vector2 = host.character.global_position
	var stage: Throw.Stage = host.combat.throw.stage
	if stage == Throw.Stage.AWAY:
		return {}
	return {
		"from": behavior.task.params.get("from", here) if stage == Throw.Stage.WALK else here,
		"to": _spot,
		"kind": _kind,
		"radius": float(behavior.task.params.get("radius", 0.0)),
	}


## Start the throw order in the running leaf's params afresh: with a throw spot (`walk`), from the
## walk to it (a throw resumed after a detour's entry, whose bang may have used the throwing hands,
## starts here too).
func _start() -> void:
	var params: Dictionary = behavior.task.params
	_kind = params.get("kind", &"")
	_spot = params.get("point", Vector2.ZERO)
	_seen = false
	_wait = -1.0
	var from: Vector2 = (params.get("from", Vector2.INF)
			if params.get("walk", false)
			else Vector2.INF)
	host.combat.throw.begin(
		int(params.get("slot", -1)),
		_spot,
		host.perception.grenades.reach(_kind),
		Vector2.INF if from == Vector2.INF else host.loco.reachable(from),
	)


## The throw is over (the burst, or it could not be made): the NPC re-decides.
func _end() -> void:
	var task: RefCounted = behavior.task
	host.combat.throw.end()
	task.drop_to_hold()
	_wait = -1.0
	task.resolved = true


class Gaze:
	extends PrimitiveGaze


	## Taking the grenade in hand and throwing it: aimed at the spot, not shot at the threat.
	func own() -> bool:
		return behavior.host.combat.throw.stage not in [Throw.Stage.WALK, Throw.Stage.AWAY]


	## Waiting out the fuse, the gun back in hand.
	func resting() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.AWAY


class Guard:
	extends PrimitiveGuard


	## A throw from a throw spot walks there.
	func covers(params: Dictionary) -> bool:
		return bool(params.get("walk", false))


	## On its walk to the throw spot: throwing where it stands, no walk.
	func covers_walk() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.WALK


	## On its walk to the throw spot.
	func keeps_out_of_views() -> bool:
		return behavior.host.combat.throw.stage == Throw.Stage.WALK


class Readout:
	extends PrimitiveReadout


	## The throw about to be made.
	func throw_plan() -> Dictionary:
		return _module().planned()
