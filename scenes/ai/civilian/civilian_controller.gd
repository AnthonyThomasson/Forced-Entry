extends Node
## AI domain: a civilian's controller (interface 7), the second sanctioned AI controller beside the
## GoalController: no brain, and not in the group `npc_controllers`, so nothing that reads an NPC's
## brain finds it. A civilian carries nothing and calmly walks the walkway graph it is handed
## (`walk_on`, docs/civilians.md; none: it stands). A civilian's death is no side's: it is logged,
## and nothing else follows from it.

## The calm walk.
const Walk := preload("res://scenes/ai/civilian/civilian_walk.gd")
## How far (px) ahead of the body its aim is held, so it keeps looking the way it faces.
const LOOK_AHEAD := 100.0

## Its calm walk's state.
var _walk := Walk.new()


func _ready() -> void:
	# A child is ready before its parent, whose own `_ready` stocks it with every item.
	get_parent().ready.connect(_empty_hands, CONNECT_ONE_SHOT)
	get_parent().died.connect(_log_death)


## Walk `ground`: `{ nodes, neighbours, blocks, buildings, solids }`, a walkway graph
## (`DistrictWalkways.of`), the rects never walked into and the footprints of what is solid on the
## streets; its pace and choices drawn from `walk_seed`. For `MatchBuilder.bind_civilians`.
func walk_on(ground: Dictionary, walk_seed: int) -> void:
	_walk.setup(ground, walk_seed)


## Whether one standing at `at` on `ground` (see `walk_on`) is shut in between what is solid. For
## `MatchBuilder`, which places none there.
static func shut_in(ground: Dictionary, at: Vector2) -> bool:
	var walk := Walk.new()
	walk.setup(ground, 0)
	return walk.shut_in(at)


## Walk the graph's edge from node `from` to node `to` now (a test's seam).
func head_for(from: int, to: int) -> void:
	_walk.head_for(from, to)


## Whether it has stopped at a node for a while: one behind it waits for it.
func pausing() -> bool:
	return _walk.pausing()


## Walk calmly, never running, looking the way it goes.
func control(character: Node, delta: float) -> void:
	var step := _walk.move(character, delta)
	character.movement.move_input = step
	character.movement.run_input = false
	var ahead: Vector2 = character.facing if step == Vector2.ZERO else step.normalized()
	character.movement.aim_point = character.global_position + ahead * LOOK_AHEAD


## Carry nothing but the bare hands: no gun, fists, key or grenade.
func _empty_hands() -> void:
	var kit := CharacterKit.new()
	kit.slots = [ItemRegistry.UNARMED_SLOT]
	kit.hold_slot = ItemRegistry.UNARMED_SLOT
	get_parent().inventory.set_loadout(kit)


## Say in the game's log that this civilian died.
func _log_death() -> void:
	GameLog.say("%s, a civilian, is dead" % get_parent().name)
