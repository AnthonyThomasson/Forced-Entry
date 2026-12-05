extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `follow` primitive's module (LD20 to LD22): keep to the spot the
## squad gives the NPC (the orders part's `squad`).

## Where its walk is going: its follow spot as last re-aimed (`Vector2.INF`: not yet).
var _to := Vector2.INF
## When (game s, `GameClock`) it last came to a stop at its spot.
var _stood := 0.0


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)


## Keep to the spot the squad gives the NPC (`Squad.follow_spot`). The walk is re-aimed only once
## that spot has moved `SquadFollowConfig.retarget` from where it is going, and is over within
## `arrive` of it or where its path ends short of one it cannot reach; a follower catching up (the
## gait's `catching_up`) whose walk target lagged its live spot re-aims at that spot there, until it
## is within `caught_up` of it. Its walk over, its catch-up is over too. There it stands facing away
## from its leader (its confinement's leash centre, the leader's live position) and, at rest with
## nothing to fight, tops up a low magazine. The watch stage shoots what it sees on the way. Its
## spot gone (it leads now, or left the squad): re-decide.
func step(_delta: float) -> void:
	var task: RefCounted = behavior.task
	var character: Node = host.character
	# Untyped: a freed squad cannot be assigned to a `Node`.
	var squad: Variant = behavior.orders.squad
	var spot: Vector2 = (squad.follow_spot(character)
			if squad != null and is_instance_valid(squad)
			else Vector2.INF)
	if spot == Vector2.INF:
		character.movement.move_input = Vector2.ZERO
		task.drop_to_hold()
		task.resolved = true
		return
	if _to == Vector2.INF or spot.distance_to(_to) > SquadFollowConfig.retarget:
		_to = spot
		task.arrived = false
	if not task.arrived:
		_note_arrival(spot)
	if not task.arrived:
		host.loco.move_to(_to, SquadFollowConfig.arrive)
		behavior.errand.aim_move()
		return
	_rest()


## In progress as long as it runs.
func ongoing() -> bool:
	return true


## A follower keeps with its leader until something forces a decision.
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	return false


## Until it is at its spot.
func walking() -> bool:
	return not behavior.task.arrived


## It stands where it is held until its spot moves on.
func way_blocked() -> void:
	behavior.task.arrived = true


## Keeping up, or by its leader.
func progress() -> String:
	return "by its leader" if behavior.task.arrived else "keeping up with its leader"


## Whether its walk, `spot` being its live spot, is over; catching up, it walks on to the live spot
## until it has caught up.
func _note_arrival(spot: Vector2) -> void:
	var task: RefCounted = behavior.task
	task.arrived = host.loco.reached(_to, SquadFollowConfig.arrive)
	if (task.arrived and behavior.gait.catching_up
			and _to.distance_to(spot) > SquadFollowConfig.arrive
			and host.character.global_position.distance_to(spot) > SquadFollowConfig.caught_up):
		# Catching up, it is not there until it has caught up: on to its live spot.
		_to = spot
		task.arrived = false
	_stood = GameClock.seconds()


## Stand at its spot, facing away from its leader, and top up a low magazine once at rest.
func _rest() -> void:
	var character: Node = host.character
	behavior.gait.catching_up = false
	character.movement.move_input = Vector2.ZERO
	var here: Vector2 = character.global_position
	var lead: Vector2 = host.perception.confinement.leash_center
	if lead != Vector2.INF and here.distance_to(lead) > 1.0:
		character.movement.aim_point = here + (here - lead).normalized() * 100.0
	# At rest once it has stood as long as a still leader does (a file walk stops between re-aims).
	if (GameClock.seconds() - _stood >= SquadFollowConfig.still_time
			and host.watch.threat.is_empty()
			and not host.perception.under_fire()
			and host.combat.magazine_low(host.tuning.context.low_ammo_fraction)):
		host.combat.top_off()


class Gait:
	extends PrimitiveGait


	## On its way to its spot.
	func may_run() -> bool:
		return not behavior.task.arrived


	## Its live spot, not the walk's last aim.
	func run_destination() -> Vector2:
		return behavior.orders.squad.follow_spot(behavior.host.character)


	## To catch up, whatever the leaf says.
	func asks_run() -> bool:
		return true


	## A run starts once it has fallen a place (`SquadFollowConfig.step`) behind its spot, and keeps
	## on until it is within `caught_up` of it.
	func run_near() -> float:
		return SquadFollowConfig.caught_up if behavior.gait.catching_up else SquadFollowConfig.step


	## While catching up: a stop on the way keeps the catch-up, and its next step runs on whatever
	## stamina is left.
	func sprinting() -> bool:
		return behavior.gait.catching_up


	## A follower catches up.
	func catches_up() -> bool:
		return true
