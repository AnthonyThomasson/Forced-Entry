extends "res://scenes/ai/behavior/primitives/primitive.gd"
## AI BEHAVIOUR sub-domain — the `follow` primitive's module (LD20 to LD22): keep to the spot the
## squad gives the NPC. The walk and the rest at the spot are the orders part's
## (`behavior_orders.gd`).


func _init(npc_behavior: Node) -> void:
	super(npc_behavior)
	gait = Gait.new(npc_behavior)


## No follow spot aimed at yet.
func begin() -> bool:
	behavior.orders.follow_to = Vector2.INF
	return true


## Keep to the spot, or rest at it.
func step(_delta: float) -> void:
	behavior.orders.apply_follow()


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


class Gait:
	extends PrimitiveGait


	## On its way to its spot.
	func may_run() -> bool:
		return not behavior.task.arrived


	## Its live spot, not the walk's last aim.
	func run_destination() -> Vector2:
		return behavior.orders.squad.follow_spot(behavior.host.character)


	## A follower catches up.
	func catches_up() -> bool:
		return true
