extends Node
## AI domain: a civilian's controller (interface 7), the second sanctioned AI controller beside the
## GoalController: no brain, and not in the group `npc_controllers`, so nothing that reads an NPC's
## brain finds it. For now a civilian stands where it is, empty-handed. A civilian's death is no
## side's: it is logged, and nothing else follows from it.

## How far (px) ahead of the body its aim is held, so it keeps looking the way it faces.
const LOOK_AHEAD := 100.0


func _ready() -> void:
	# A child is ready before its parent, whose own `_ready` stocks it with every item.
	get_parent().ready.connect(_empty_hands, CONNECT_ONE_SHOT)
	get_parent().died.connect(_log_death)


## Stand: no walk, no run, looking the way it already faces.
func control(character: Node, _delta: float) -> void:
	character.movement.move_input = Vector2.ZERO
	character.movement.run_input = false
	character.movement.aim_point = character.global_position + character.facing * LOOK_AHEAD


## Carry nothing but the bare hands: no gun, fists, key or grenade.
func _empty_hands() -> void:
	var kit := CharacterKit.new()
	kit.slots = [ItemRegistry.UNARMED_SLOT]
	kit.hold_slot = ItemRegistry.UNARMED_SLOT
	get_parent().inventory.set_loadout(kit)


## Say in the game's log that this civilian died.
func _log_death() -> void:
	GameLog.say("%s, a civilian, is dead" % get_parent().name)
