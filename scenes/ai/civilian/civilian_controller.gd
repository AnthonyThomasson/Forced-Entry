class_name CivilianController
extends Node
## AI domain: a civilian's controller (interface 7), the second sanctioned AI controller beside the
## GoalController: no brain, and not in the group `npc_controllers`, so nothing that reads an NPC's
## brain finds it. A civilian carries nothing and calmly walks the walkway graph it is handed
## (`walk_on`, docs/civilians.md; none: it stands), and flees the shooting it hears
## (`civilian_flight.gd`). A civilian's death is no side's: it is logged, and nothing else follows
## from it.

## The calm walk.
const Walk := preload("res://scenes/ai/civilian/civilian_walk.gd")
## Its flight from shooting.
const Flight := preload("res://scenes/ai/civilian/civilian_flight.gd")
## The hide spots of the civilians bound together.
const Spots := preload("res://scenes/ai/civilian/civilian_hide_spots.gd")
## How far (px) ahead of the body its aim is held, so it keeps looking the way it faces.
const LOOK_AHEAD := 100.0

## Its calm walk's state.
var _walk := Walk.new()
## Its flight's state.
var _flight := Flight.new()
## Whether it has let go (`let_go`): it hears and does nothing more.
var _gone := false


func _ready() -> void:
	# A child is ready before its parent, whose own `_ready` stocks it with every item.
	get_parent().ready.connect(_empty_hands, CONNECT_ONE_SHOT)
	get_parent().health.died.connect(_on_died)
	EventBus.posted.connect(_on_event)


## Walk `ground`, only reading it: its walkway graph, the rects never walked into, the parking
## lots' rects (walked round, never across) and the footprints of what is solid on the streets; its
## pace and choices drawn from `walk_seed`. Fleeing, it also reads the rects of the rooms it may
## hide in, the house's rect and the district's. `spots` are the hide spots of the civilians bound
## to this ground together, who so never take one spot; none: its own. For
## `MatchCivilians.populate`.
func walk_on(ground: CivilianGround, walk_seed: int, spots: Spots = null) -> void:
	_walk.setup(ground, walk_seed)
	_flight.setup(ground, spots if spots != null else Spots.new())


## Whether one standing at `at` on `ground` (see `walk_on`) is shut in between what is solid. For
## `MatchCivilians`, which places none there.
static func shut_in(ground: CivilianGround, at: Vector2) -> bool:
	var walk := Walk.new()
	walk.setup(ground, 0)
	return walk.shut_in(at)


## Walk the graph's edge from node `from` to node `to` now (a test's seam).
func head_for(from: int, to: int) -> void:
	_walk.head_for(from, to)


## Whether it has stopped at a node for a while: one behind it waits for it.
func pausing() -> bool:
	return not _flight.active() and _walk.pausing()


## Whether it stands waiting on its calm walk, with no way by, for `other`.
func waits_for(other: Node2D) -> bool:
	return not _flight.active() and _walk.waits_for(other)


## Whether it holds to its way, having just given way to another it stood off.
func holds_its_way() -> bool:
	return _walk.holds_its_way()


## Flee while there is something to flee; else walk calmly, never running, looking the way it goes.
func control(character: Node, delta: float) -> void:
	if _gone:
		return
	_walk.note((character as Node2D).global_position)
	if _flight.active():
		if not _flight.move(character, delta, _walk):
			_walk.rejoin()
		return
	var step := _walk.move(character, delta)
	character.movement.move_input = step
	character.movement.run_input = false
	var ahead: Vector2 = character.facing if step == Vector2.ZERO else step.normalized()
	character.movement.aim_point = character.global_position + ahead * LOOK_AHEAD


## Let go of its hiding spot and any search under way, and heed no more noise: it has died, or it
## leaves the match (`MatchCivilians.leave`). From here on it hears and does nothing, the event
## being posted included (a disconnect takes effect from the next one) and the rest of this frame.
func let_go() -> void:
	_gone = true
	_flight.drop(get_parent())
	_flight.forget_noises()
	if EventBus.posted.is_connected(_on_event):
		EventBus.posted.disconnect(_on_event)


## Carry nothing but the bare hands: no gun, fists, key or grenade.
func _empty_hands() -> void:
	var kit := CharacterKit.new()
	kit.slots = [ItemRegistry.UNARMED_SLOT]
	kit.hold_slot = ItemRegistry.UNARMED_SLOT
	get_parent().inventory.set_loadout(kit)


## Hear the shooting: a shot or a burst within earshot, and a hit on itself (a burst's own hits
## aside: the burst has been heard).
func _on_event(topic: StringName, data: Dictionary) -> void:
	if _gone or (topic != &"shot" and topic != &"explosion" and topic != &"hit"):
		return
	var body := get_parent() as Node2D
	if body.health.is_dead:
		return
	if topic == &"hit":
		if data.get("victim") == body and data.get("outcome") != &"blast":
			_flight.struck(data["position"], data["direction"])
		return
	var at: Vector2 = data["position"]
	if body.global_position.distance_to(at) <= CivilianFlightTuning.hearing_range:
		_flight.hear(at)


## Say in the game's log that this civilian died, and let its hiding spot go.
func _on_died() -> void:
	let_go()
	GameLog.say("%s, a civilian, is dead" % get_parent().name)
