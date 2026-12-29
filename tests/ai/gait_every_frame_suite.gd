extends UnitSuite
## Native unit suite (pure logic): `Behavior.gait.needs_every_frame` (`behavior_gait.gd`, the beat's
## wake list in `beat.md`), one clause at a time against a stand-in behaviour: every part at rest
## leaves the NPC on its beat, and each clause set alone wakes it. Dropping any one clause from the
## function fails the case that sets only it.

const DoorwayBuilder := preload("res://tests/_ai/doorway_builder.gd")
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const Gait := preload("res://scenes/ai/behavior/behavior_gait.gd")
const EntryPrimitive := preload("res://scenes/ai/behavior/primitives/entry.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
const DOORWAY := Vector2(500, 300)


## A gait on a resting behaviour: no leaf, the NPC far from the doorway.
func _rest() -> Array:
	var behavior: FakeBehavior = auto_free(FakeBehavior.new())
	auto_free(behavior.host.character)
	behavior.host.character.global_position = DOORWAY + Vector2(1000, 0)
	behavior.gait = Gait.new(behavior)
	return [behavior.gait, behavior]


## Whether the gait of a behaviour `setup` has changed needs every frame.
func _wakes(setup: Callable) -> bool:
	var rest := _rest()
	setup.call(rest[1])
	return rest[0].needs_every_frame()


func test_at_rest_it_stays_on_its_beat() -> void:
	assert_bool(_wakes(func(_b): pass)).is_false()
	assert_bool(_wakes(func(b): b.task.primitive = &"entry")) \
		.override_failure_message("an entry approach 1000 px from its doorway coasts") \
		.is_false()


func test_a_committed_npc_wakes_it_even_on_an_entry_approach_far_off() -> void:
	# The bang's thrower walks out to its throw spot in the approach phase: committed, not close.
	assert_bool(_wakes(func(b):
		b.task.primitive = &"entry"
		b.committed_now = true
	)).is_true()


func test_a_throw_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.task.primitive = &"throw")).is_true()


func test_a_door_being_worked_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.host.loco.leaves.door = true)).is_true()


func test_a_detour_round_a_refused_door_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.host.loco.leaves.detour = true)).is_true()


func test_a_grenade_evade_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.grenades.evade = true)).is_true()


func test_a_primed_ambusher_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.orders.prime = true)).is_true()


func test_a_blind_npc_wakes_it() -> void:
	assert_bool(_wakes(func(b): b.host.character.stun.blind = true)).is_true()


func test_an_entry_approach_wakes_it_within_two_hundred_px_of_its_doorway() -> void:
	var near := func(away: float) -> bool:
		return _wakes(func(b):
			b.task.primitive = &"entry"
			b.host.character.global_position = DOORWAY + Vector2(away, 0)
		)
	assert_bool(near.call(EntryPrimitive.ENTRY_FAR - 1.0)).is_true()
	assert_bool(near.call(EntryPrimitive.ENTRY_FAR + 1.0)).is_false()


func test_a_guards_detour_wakes_an_entry_approach_wherever_it_is() -> void:
	assert_bool(_wakes(func(b):
		b.task.primitive = &"entry"
		b.entry_run.detouring = true
	)).is_true()


func test_an_entry_with_no_doorway_read_yet_wakes_it() -> void:
	assert_bool(_wakes(func(b):
		b.task.primitive = &"entry"
		b.entry_run.entry.state.geo = null
	)).is_true()


func test_an_entry_past_its_approach_wakes_it_wherever_it_is() -> void:
	assert_bool(_wakes(func(b):
		b.task.primitive = &"entry"
		b.entry_run.entry.state.phase = "stack"
	)).is_true()


## One stand-in part, with every flag and answer the gait reads of any of its parts (a part reads
## only its own: the door leaves `door` and `detour`, the grenades `evade`, the orders `prime`, the
## stun `blind`).
class Part:
	extends RefCounted
	var door := false
	var detour := false
	var evade := false
	var prime := false
	var blind := false
	var leaves: Part


	func working() -> bool:
		return door


	func detouring() -> bool:
		return detour


	func evading() -> bool:
		return evade


	func primed() -> bool:
		return prime


	func is_blind() -> bool:
		return blind


## The entry run the gait reads: what its entry is doing, and whether it detours.
class FakeEntryRun:
	extends RefCounted
	var entry := FakeEntry.new()
	var detouring := false


	func doing() -> EntryState.Doing:
		return entry.state.doing()


	func order() -> Dictionary:
		return { "paused": detouring }


## The entry the gait reads: the real entry state, on its approach to `DOORWAY`.
class FakeEntry:
	extends RefCounted
	var state := EntryState.new()


	func _init() -> void:
		state.phase = "approach"
		state.geo = DoorwayBuilder.way({ "pos": DOORWAY })


## The character and the locomotion the gait reads (both nodes): where it stands, its stun and the
## locomotion's leaves.
class FakeCharacter:
	extends Node2D
	var stun := Part.new()
	var leaves: Part


## The behaviour's side of the gait: the parts it reaches, all at rest.
class FakeBehavior:
	extends Node
	var task := RunningLeaf.new()
	var host := BehaviorHost.new()
	## The gait under test.
	var gait: Gait
	var entry_run := FakeEntryRun.new()
	var grenades := Part.new()
	var orders := Part.new()
	var committed_now := false


	func _init() -> void:
		host.character = FakeCharacter.new()
		host.loco = FakeCharacter.new()
		host.loco.leaves = Part.new()
		add_child(host.loco)


	func committed() -> bool:
		return committed_now
