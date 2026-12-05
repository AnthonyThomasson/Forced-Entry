class_name DrivenBody
extends AnimatableBody3D
## General domain, the base of a 3D body its owner drives in the twin space (interface 29): a
## standing house door's leaf. Its own script moves it and writes the 2D follower in the one step,
## so the twin space follows nothing; it only hands the follower over. A kind overrides
## `take_over`; calling it on one that did not is an error.


## The twin space's hand-over: the plan handle `follower` is written by this body from now on.
func take_over(_follower: Node2D) -> void:
	push_error("DrivenBody.take_over is not overridden by %s" % self)
