extends RefCounted
## AI BEHAVIOUR sub-domain — a primitive module's gait, the base: the posture it takes and whether
## it travels somewhere it may run to. The shared rules are the gait's (`behavior_gait.gd`). A part
## of a `Primitive`; it holds its Behavior (a node, so no reference cycle).

## The behaviour it belongs to.
var behavior: Node


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior


## The posture it takes outside a run and an evade; `in_fight`: a hostile is known or shots are
## landing. Only a crouch outside a fight is its own choice.
func posture(_in_fight: bool) -> StringName:
	return &"stand"


## Whether it is travelling to a destination it may run to.
func may_run() -> bool:
	return false


## The destination a run goes to.
func run_destination() -> Vector2:
	return behavior.task.point


## Whether it runs to catch up with a spot that moves (LD21): it asks to run whatever the leaf says,
## and the gait keeps the catch-up while it is the running primitive.
func catches_up() -> bool:
	return false
