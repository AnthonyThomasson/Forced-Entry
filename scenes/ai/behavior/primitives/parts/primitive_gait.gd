extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's gait, the base: the posture it takes, whether its
## walk (`Primitive.walking`) may be run, and how an order and the leash take that walk. The shared
## rules are the gait's (`behavior_gait.gd`) and the orders part's (`behavior_orders.gd`). A part of
## a `Primitive`; it holds its Behavior (a node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## The posture it takes outside a run and an evade; `in_fight`: a hostile is known or shots are
## landing. Only a crouch outside a fight is its own choice.
func posture(_in_fight: bool) -> StringName:
	return &"stand"


## Whether its walk may be run: false for one that never is, whatever the leaf asks.
func may_run() -> bool:
	return true


## Whether its walk is part of a fight, which an order does not stop (`docs/leadership.md` LD6): the
## fight goes on until the decision made knowing the order lands.
func walk_is_fight() -> bool:
	return false


## Whether the leash break waits for its walk (LD23): the NPC is on its way somewhere it chose.
func leash_waits() -> bool:
	return true


## The destination a run goes to.
func run_destination() -> Vector2:
	return behavior.task.point


## Whether it asks to run (under fire it runs unasked): the leaf's `run`.
func asks_run() -> bool:
	return behavior.task.params.get("run", false)


## How far (px) from its destination it has to be for a run.
func run_near() -> float:
	return behavior.host.tuning.pace.run_min_distance


## Whether it is in a run already, which goes on whatever stamina is left.
func sprinting() -> bool:
	return behavior.host.character.movement.is_running()


## Whether it runs to catch up with a spot that moves (LD21): the gait keeps the catch-up
## (`catching_up`) while it is the running primitive.
func catches_up() -> bool:
	return false
