extends RefCounted
## The stand-ins behind `walk_probe.gd`'s stand-in behaviour (not a test): the body, the
## locomotion, the perception, the combat and the plain data its other parts are read for.

## Where the stand-in NPC stands.
const HERE := Vector2(100, 100)


## The body, with the real movement component.
class FakeCharacter:
	extends Node2D
	var movement := CharacterMovement.new(self)
	var use := Data.new()


	func _init() -> void:
		position = HERE


## The locomotion a module walks with: what it was asked to walk to, and whether it is there.
class FakeLoco:
	extends Node
	## Every `move_to`, as `[to, reach]`.
	var walks: Array = []
	## How often the walk ahead was read (the entry guard's read).
	var paths_read := 0
	## The body walking, where `reached` measures from.
	var walker: Node2D


	func move_to(to: Vector2, reach := -1.0) -> void:
		walks.append([to, reach])


	func reached(to: Vector2, reach := 4.0) -> bool:
		return walker.position.distance_to(to) <= reach


	func reachable(to: Vector2) -> Vector2:
		return to


	func path_ahead() -> Dictionary:
		paths_read += 1
		return {}


	## What the combat read-out asks of it: nothing to add.
	func debug_state() -> Dictionary:
		return {}


class FakePerception:
	extends Node
	var confinement := Data.new()
	var shot_at := false


	func under_fire() -> bool:
		return shot_at


## The combat, its magazine low when told, counting the top-offs.
class FakeCombat:
	extends "res://scenes/ai/behavior/combat.gd"
	var low := false
	var top_offs := 0


	func magazine_low(_fraction: float) -> bool:
		return low


	func top_off() -> bool:
		top_offs += 1
		return true


## The plain data the parts read of a part or component not stood in for in full: the grenades'
## evade, the fight's contact, the objects in reach and the confinement's leash.
class Data:
	extends RefCounted
	var evade := {}
	var engage_id := 1
	var engage_pos := Vector2(900, 100)
	var hostiles: Array = []
	var reach: Array = []
	var leash_center := Vector2.INF


	func interactions_in_reach() -> Array:
		return reach
