extends UnitSuite
## Native unit suite (pure logic): `EntryRun` (`behavior/entry_run.gd`), the one owner of the
## running entry's lifecycle, over a stand-in behaviour and no world: an ENTER adopted waits a tick
## to begin; an entry detour pauses the running order as a whole `RunningLeaf` and hands it back; a
## new order carries on behind a detour; `interrupt` ends whatever runs, telling the stack only
## when it has been heard. The entry is injected: a stand-in where it would need a doorway to
## begin, a real `Entry` where what goes out on the radio is the point.

const EntryRun := preload("res://scenes/ai/behavior/entry_run.gd")
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const Entries := preload("res://scenes/ai/behavior/behavior_entries.gd")
const Entry := preload("res://scenes/ai/behavior/entry.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const Combat := preload("res://scenes/ai/behavior/combat.gd")
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
## The doorway a detour goes through.
const GATE := { "opening": "door_3", "into": "kitchen" }
const ENTER_PARAMS := { "opening": "door_1", "into": "hall" }
## The commitment cap the tests set, unlike any default.
const COMMIT_CAP := 9.0


## An `EntryRun` over a resting stand-in behaviour and `entry`: `[run, behavior]`.
func _run(entry: RefCounted = null) -> Array:
	var behavior: FakeBehavior = auto_free(FakeBehavior.new())
	auto_free(behavior.host.character)
	behavior.host.tuning = auto_free(NpcTuning.defaults())
	behavior.host.tuning.decision.max_commit_time = COMMIT_CAP
	behavior.entry_run = EntryRun.new(behavior, entry if entry != null else FakeEntry.new())
	behavior.entries = Entries.new(behavior)
	return [behavior.entry_run, behavior]


## A walk order under way in `behavior`: a move with some of it behind it.
func _walking(behavior: FakeBehavior) -> RunningLeaf:
	var task: RunningLeaf = behavior.task
	task.primitive = &"move"
	task.params = { "point": Vector2(40, 50) }
	task.path = ["search", "yard"]
	task.labels = ["SEARCH", "the yard"]
	task.leaf_ms = 1234
	task.point = Vector2(40, 50)
	task.arrived = true
	task.commit_timer = 0.5
	return task


## Take `leaf` as the behaviour does: what `set_leaf` hands `adopt`.
func _writer(behavior: FakeBehavior) -> Callable:
	return func(leaf: Dictionary) -> void:
		behavior.task.primitive = leaf["primitive"]
		behavior.task.params = leaf["params"]
		behavior.task.path = leaf.get("path", [])
		behavior.task.labels = leaf.get("labels", [])
		behavior.task.leaf_ms = leaf.get("leaf_ms", 0)


## The doorways `behavior`'s guard is leaving alone.
func _left_alone(behavior: FakeBehavior) -> Array:
	return behavior.entries.debug_view()["guard"]["rearm"].map(func(r): return r["opening"])


## A real entry on its way, its claim queued; `heard`: the claim has gone out.
func _claimed(heard: bool) -> Entry:
	var entry := Entry.new()
	entry.state.phase = "stack"
	entry.radio.say(entry, "claim", { "claim_frame": 0 })
	if heard:
		entry.take_calls()
	return entry


func _steps(entry: Entry) -> Array:
	return entry.take_calls().map(func(c): return c["entry_step"])


func test_an_adopted_enter_runs_from_the_start_and_begins_on_its_first_tick() -> void:
	var entry := FakeEntry.new()
	var made := _run(entry)
	var run: EntryRun = made[0]
	run.adopt({ "primitive": &"entry", "params": ENTER_PARAMS }, _writer(made[1]))
	assert_bool(run.running()).is_true()
	assert_int(run.doing()).is_equal(EntryState.Doing.NONE)
	assert_dict(run.order()).is_equal(
		{ "primitive": &"entry", "params": ENTER_PARAMS, "paused": false }
	)
	assert_array(entry.begun).is_empty()
	run.tick(0.1, false, true)
	assert_array(entry.begun).is_equal([ENTER_PARAMS])
	assert_int(run.doing()).is_equal(EntryState.Doing.APPROACHING)
	assert_array(entry.seen).is_equal([[false, true]])


func test_an_adopted_walk_runs_no_entry() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	run.adopt({ "primitive": &"move", "params": {} }, _writer(made[1]))
	assert_bool(run.running()).is_false()


func test_a_detour_runs_an_entry_and_keeps_the_order_whole_behind_it() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var walk := _walking(behavior)
	run.detour(GATE)
	assert_str(behavior.task.primitive).is_equal("entry")
	assert_dict(behavior.task.params).is_equal(
		{ "opening": "door_3", "into": "kitchen", "secure": false }
	)
	assert_bool(run.running()).is_true()
	# What the NPC is doing still reads as its order, since when it took it.
	assert_array(behavior.task.path).is_equal(["search", "yard"])
	assert_array(behavior.task.labels).is_equal(["SEARCH", "the yard"])
	assert_int(behavior.task.leaf_ms).is_equal(1234)
	assert_dict(run.order()).is_equal(
		{ "primitive": &"move", "params": { "point": Vector2(40, 50) }, "paused": true }
	)
	assert_object(behavior.task).is_not_same(walk)
	assert_str(walk.primitive).is_equal("move")


func test_the_paused_order_comes_back_when_the_detours_entry_is_over() -> void:
	var entry := FakeEntry.new()
	var made := _run(entry)
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var walk := _walking(behavior)
	# What the walk knows of itself is its module's.
	var module: RefCounted = walk.module(behavior)
	run.detour(GATE)
	run.tick(0.1, false, false)
	# What happens while the detour runs is not lost with it.
	behavior.task.resolved = true
	behavior.task.resolve_reason = "after the bang"
	behavior.task.tactic_timer = -2.0
	entry.over = true
	run.tick(0.1, false, false)
	assert_object(behavior.task).is_same(walk)
	assert_bool(run.running()).is_false()
	assert_bool(run.order()["paused"]).is_false()
	assert_str(walk.primitive).is_equal("move")
	assert_bool(walk.arrived).is_true()
	assert_object(walk.module(behavior)).is_same(module)
	assert_bool(walk.resolved).is_true()
	assert_str(walk.resolve_reason).is_equal("after the bang")
	assert_float(walk.tactic_timer).is_equal(-2.0)
	assert_float(walk.commit_timer).is_equal(COMMIT_CAP)
	assert_array(behavior.thrown_from).is_empty()
	# The room was not cleared: the guard leaves that doorway alone for a while.
	assert_array(_left_alone(behavior)).is_equal(["door_3"])


func test_a_paused_order_keeps_its_primitive_module_behind_a_detour() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var walk := _walking(behavior)
	var module: RefCounted = walk.module(behavior)
	run.detour(GATE)
	assert_object(behavior.task.module(behavior)).is_not_same(module)
	run.cancel_detour()
	assert_object(behavior.task.module(behavior)).is_same(module)


func test_a_paused_throw_starts_its_throw_again() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var throw := _walking(behavior)
	throw.primitive = &"throw"
	run.detour(GATE)
	run.cancel_detour()
	assert_array(behavior.thrown_from).is_equal([throw])


func test_a_cancelled_detour_gives_the_entry_up_and_resumes_the_order() -> void:
	var entry := _claimed(true)
	var made := _run(entry)
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var walk := _walking(behavior)
	run.detour(GATE)
	entry.state.phase = "stack"
	run.cancel_detour()
	assert_array(_steps(entry)).is_equal(["abort"])
	assert_object(behavior.task).is_same(walk)
	assert_bool(run.running()).is_false()
	assert_array(_left_alone(behavior)).is_equal(["door_3"])


func test_a_paused_enter_is_given_up_and_starts_afresh_after_the_detour() -> void:
	var entry := FakeEntry.new()
	var made := _run(entry)
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	run.adopt({ "primitive": &"entry", "params": ENTER_PARAMS }, _writer(behavior))
	run.tick(0.1, false, false)
	run.detour(GATE)
	assert_array(entry.told).is_equal([&"abort"])
	run.tick(0.1, false, false)
	entry.over = true
	run.tick(0.1, false, false)
	entry.over = false
	assert_dict(behavior.task.params).is_equal(ENTER_PARAMS)
	assert_bool(run.running()).is_true()
	run.tick(0.1, false, false)
	assert_array(entry.begun.slice(-1)).is_equal([ENTER_PARAMS])


func test_a_walk_the_guard_covers_replaces_the_order_behind_a_detour() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	_walking(behavior)
	run.detour(GATE)
	var leaf := {
		"primitive": &"engage", "params": { "target_id": 7 }, "path": ["combat", "t_7"],
		"labels": ["COMBAT"], "leaf_ms": 5678,
	}
	assert_bool(run.carries(leaf)).is_true()
	run.adopt(leaf, _writer(behavior))
	assert_str(behavior.task.primitive).is_equal("entry")
	assert_str(behavior.task.params["opening"]).is_equal("door_3")
	# The detour now reads as the new order, since when it took it.
	assert_array(behavior.task.path).is_equal(["combat", "t_7"])
	assert_array(behavior.task.labels).is_equal(["COMBAT"])
	assert_int(behavior.task.leaf_ms).is_equal(5678)
	assert_dict(run.order()).is_equal(
		{ "primitive": &"engage", "params": { "target_id": 7 }, "paused": true }
	)
	run.cancel_detour()
	assert_str(behavior.task.primitive).is_equal("engage")
	assert_array(behavior.task.labels).is_equal(["COMBAT"])


func test_an_order_being_written_behind_a_detour_never_reads_as_the_one_it_replaces() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	_walking(behavior)
	run.detour(GATE)
	var write := _writer(behavior)
	var read: Array = []
	run.adopt({ "primitive": &"interact", "params": { "id": "sit" } }, func(leaf: Dictionary):
		write.call(leaf)
		read.append(run.order())
	)
	assert_array(read).is_equal(
		[{ "primitive": &"interact", "params": { "id": "sit" }, "paused": false }]
	)
	assert_bool(run.order()["paused"]).is_true()


func test_a_resolve_raised_while_a_carried_order_is_written_stays_on_the_running_leaf() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	_walking(behavior)
	run.detour(GATE)
	var write := _writer(behavior)
	# A fight whose target was lost while it was decided: held, and due a new decision.
	run.adopt({ "primitive": &"engage", "params": {} }, func(leaf: Dictionary):
		write.call(leaf)
		behavior.task.primitive = &"hold"
		behavior.task.resolved = true
	)
	assert_str(behavior.task.primitive).is_equal("entry")
	assert_bool(behavior.task.resolved).is_true()


func test_an_enter_carried_behind_a_committed_detour_is_pending_again_after_it() -> void:
	var entry := FakeEntry.new()
	var made := _run(entry)
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	_walking(behavior)
	run.detour(GATE)
	run.tick(0.1, false, false)
	behavior.committed_now = true
	var enter := { "primitive": &"entry", "params": ENTER_PARAMS }
	assert_bool(run.carries(enter)).is_true()
	run.adopt(enter, _writer(behavior))
	assert_str(behavior.task.params["opening"]).is_equal("door_3")
	run.tick(0.1, false, false)
	assert_int(entry.begun.size()).is_equal(1)  # The detour's entry runs on, not begun again.
	entry.over = true
	run.tick(0.1, false, false)
	entry.over = false
	assert_dict(behavior.task.params).is_equal(ENTER_PARAMS)
	assert_bool(run.running()).is_true()
	assert_bool(run.order()["paused"]).is_false()
	run.tick(0.1, false, false)
	assert_array(entry.begun.slice(-1)).is_equal([ENTER_PARAMS])


func test_a_detour_carries_only_what_the_guard_covers_unless_it_is_committed() -> void:
	var made := _run()
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	var retreat := { "primitive": &"move", "params": { "entry_guard": false } }
	var walk := { "primitive": &"move", "params": {} }
	assert_bool(run.carries(walk)).is_false()  # No detour to carry it behind.
	_walking(behavior)
	run.detour(GATE)
	assert_bool(run.carries(retreat)).is_false()
	behavior.committed_now = true
	assert_bool(run.carries(retreat)).is_true()


func test_interrupting_a_detour_the_stack_heard_gives_it_up_and_drops_the_order() -> void:
	var entry := _claimed(true)
	var made := _run(entry)
	var run: EntryRun = made[0]
	var behavior: FakeBehavior = made[1]
	_walking(behavior)
	run.detour(GATE)
	entry.state.phase = "stack"
	run.interrupt(&"evade")
	assert_array(_steps(entry)).is_equal(["abort"])
	assert_bool(run.running()).is_false()
	assert_bool(run.order()["paused"]).is_false()
	assert_array(_left_alone(behavior)).is_equal(["door_3"])
	assert_str(run.interrupted).is_equal("evade")


func test_interrupting_an_entry_never_heard_says_nothing() -> void:
	var entry := _claimed(false)
	var made := _run(entry)
	var run: EntryRun = made[0]
	run.interrupt(&"new_order")
	assert_array(_steps(entry)).is_empty()
	assert_bool(run.running()).is_false()
	assert_array(_left_alone(made[1])).is_empty()


func test_interrupting_a_pending_enter_keeps_it_from_beginning() -> void:
	var entry := FakeEntry.new()
	var made := _run(entry)
	var run: EntryRun = made[0]
	run.adopt({ "primitive": &"entry", "params": ENTER_PARAMS }, _writer(made[1]))
	run.interrupt(&"no_decision")
	assert_bool(run.running()).is_false()
	assert_str(run.interrupted).is_equal("no_decision")


func test_interrupting_with_no_entry_running_records_nothing() -> void:
	var run: EntryRun = _run(Entry.new())[0]
	run.interrupt(&"new_order")
	assert_str(run.interrupted).is_equal("")


## The entry a tick drives, with no doorway: it begins at once, and is over when told.
class FakeEntry:
	extends RefCounted
	var state := EntryState.new()
	var begun: Array = []
	var seen: Array = []
	var told: Array = []
	var over := false


	func laid(_params: Dictionary) -> bool:
		return true


	func begin(params: Dictionary) -> bool:
		begun.append(params)
		state.opening = params["opening"]
		state.into = params["into"]
		state.phase = "approach"
		return true


	func step(_delta: float, gaze_held: bool, hostile_in_view: bool) -> bool:
		seen.append([gaze_held, hostile_in_view])
		if over:
			state.phase = "done"
		return over


	func end(step_told := &"") -> void:
		if step_told != &"" and state.running():
			told.append(step_told)
			state.phase = "done"


	func hold_claim_back(held: bool) -> void:
		state.held_back = held


	func holding_for_go() -> bool:
		return false


	func throwing() -> bool:
		return false


	func debug_view() -> Dictionary:
		return {}


## The combat's throw part, noting the running leaf at each throw it begins.
class FakeThrow:
	extends Throw
	var behavior: Node


	func begin(slot: int, to: Vector2, let_go: float, throw_from := Vector2.INF) -> void:
		behavior.thrown_from.append(behavior.task)
		super(slot, to, let_go, throw_from)


## A stand-in part, with every answer the run, its guard and a throw order's start ask of any of
## them: a quiet house, nothing under fire, no room cleared.
class Part:
	extends RefCounted
	var move_input := Vector2.ZERO


	func reach(_kind: StringName) -> float:
		return 40.0


	func under_fire() -> bool:
		return false


	func is_cleared(_room: String) -> bool:
		return false


	func avoided() -> Array:
		return []


## The perception and the locomotion the guard reads, and the character the run stills, all nodes.
class FakeNode:
	extends Node
	var movement := Part.new()
	var entry := Part.new()
	var views := Part.new()
	var grenades := Part.new()


	func under_fire() -> bool:
		return false


	func debug_state() -> Dictionary:
		return {}


	func path_ahead() -> Dictionary:
		return {}


## The behaviour's side of the entry run: the running leaf and the parts the run and its guard
## reach.
class FakeBehavior:
	extends Node
	var task := RunningLeaf.new()
	var entry_run: RefCounted
	var entries: RefCounted
	## The running leaf at each throw order begun.
	var thrown_from: Array = []
	var rooms: Array = []
	var committed_now := false
	var host := BehaviorHost.new()


	func _init() -> void:
		host.combat = Combat.new()
		var throw := FakeThrow.new()
		throw.behavior = self
		host.combat.throw = throw
		host.character = FakeNode.new()
		host.perception = FakeNode.new()
		host.loco = FakeNode.new()
		add_child(host.perception)
		add_child(host.loco)


	func committed() -> bool:
		return committed_now
