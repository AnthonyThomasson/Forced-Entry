extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `defend` primitive's module: walk to the post and hold it, the gun
## on its doorway (LD8, D2). The order's steps it radios are the orders part's
## (`behavior_orders.gd`).

## How close (px) a defender walks into its defend spot.
const DEFEND_REACH := 8.0
## How far (px) a defender at its post may be pushed off its defend spot before it walks back.
const DEFEND_DRIFT := 24.0


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)
	gaze = Gaze.new(npc_behavior)
	guard = Guard.new(npc_behavior)


## Its post: the leaf's `spot` (where it stands with none), snapped onto the navmesh.
func begin() -> bool:
	var spot: Vector2 = behavior.task.params.get("spot", host.character.global_position)
	behavior.task.point = host.loco.reachable(spot)
	return true


## Walk to the defend spot (a guarded walk where the entry guard applies, as any walk), then hold
## it, still; the watch stage keeps the gun on its doorway, or turns it among the room's doorways,
## and on a threat in sight. Pushed off the spot, it walks back. It says `in_position` on the radio
## once there. An empty gun is reloaded meanwhile, as in a hold. An ambush (LD15) is the same walk
## and hold at its post, crouched, its gun on the threshold.
func step(_delta: float) -> void:
	var task: RefCounted = behavior.task
	var loco: Node = host.loco
	if task.arrived and host.character.global_position.distance_to(task.point) > DEFEND_DRIFT:
		task.arrived = false
	if not task.arrived:
		task.arrived = loco.reached(task.point, DEFEND_REACH)
		if task.arrived:
			behavior.orders.say_step("in_position")
	if not task.arrived:
		loco.move_to(task.point, DEFEND_REACH)
		behavior.errand.aim_move()
		return
	_stand()


## In progress as long as it runs: on its way, or holding the post.
func ongoing() -> bool:
	return true


## On the way, the walk's safety cap; at its post it holds as long as the order stands, until a
## fight it began from there (its shots keep it engaged) is the decision's to weigh, in the room
## (LD8).
func wants_decision(_decide_timer_elapsed: bool) -> bool:
	if not behavior.task.arrived:
		return behavior.task.commit_timer <= 0.0
	return host.perception.engaged_fresh()


## Until it is at its post.
func walking() -> bool:
	return not behavior.task.arrived


## Re-plan.
func way_blocked() -> void:
	_resolve_blocked()


## On its way to its post, or holding the room.
func progress() -> String:
	return "holding the room" if behavior.task.arrived else "on the way to its post"


class Gait:
	extends PrimitiveGait


	## In position, it fights in place: crouched in a fight.
	func posture(in_fight: bool) -> StringName:
		return &"crouch" if in_fight and behavior.task.arrived else &"stand"


	## On its way to its post.
	func may_run() -> bool:
		return not behavior.task.arrived


class Gaze:
	extends PrimitiveGaze


	## At its post it has nowhere in particular to look but its doorway.
	func resting() -> bool:
		return behavior.task.arrived


	## A defender's gun on its own doorway (D2), an ambusher's on the threshold (LD15).
	func door() -> Variant:
		return behavior.task.params.get("door_pos")


class Guard:
	extends PrimitiveGuard


	## A walk the guard covers.
	func covers(_params: Dictionary) -> bool:
		return true


	## On its way: at its post it holds.
	func covers_walk() -> bool:
		return not behavior.task.arrived


	## Unless it is a retreat (`entry_guard` off).
	func keeps_out_of_views() -> bool:
		return bool(behavior.task.params.get("entry_guard", true))
