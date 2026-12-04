class_name WalkerBody
extends CharacterBody3D
## General domain, the base of a 3D body that walks its 2D footprint in the twin space
## (`TwinSpace.walker_of`, interface 29): a character's. Its owner moves it and writes the plan
## handle itself; the twin space only hands it over, tells it of a script's move and runs its hook.
## A kind overrides every function here but `twin_update`; calling one it did not is an error.


## The twin space's hand-over: this body takes the plan handle `footprint`'s place as the truth.
func take_over(_footprint: Node2D) -> void:
	push_error("WalkerBody.take_over is not overridden by %s" % self)


## The twin space's per-frame hook: a plan handle `footprint` a script moved puts the body there.
func follow(_footprint: Node2D) -> void:
	push_error("WalkerBody.follow is not overridden by %s" % self)


## The plan velocity (px/s) the body covered last frame.
func real_velocity() -> Vector2:
	push_error("WalkerBody.real_velocity is not overridden by %s" % self)
	return Vector2.ZERO


## The twin space's per-frame hook, run after `follow`: nothing here.
func twin_update(_footprint: Node2D) -> void:
	pass
