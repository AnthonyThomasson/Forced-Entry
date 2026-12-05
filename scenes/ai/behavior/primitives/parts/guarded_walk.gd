extends "res://scenes/ai/behavior/primitives/parts/primitive_guard.gd"
## AI BEHAVIOUR sub-domain — the guard part of a primitive whose every walk the entry guard covers
## (a move, an engage, an interaction, a defender's or an ambusher's to its post).


## Whatever the leaf's params: a retreat's exemption is the shared rule's.
func covers(_params: Dictionary) -> bool:
	return true
