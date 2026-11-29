extends UnitSuite
## Native unit suite (pure logic): `Entry.end(step)`, the one way an entry's phase becomes `done`,
## and its radio rule (a step is said only by an entry that is on the air; one none of whose steps
## has gone out drops what it queued), and what the entry reads as doing in each phase, with the
## status line that goes with it (which Von's snapshot carries, so its words are recorded).

const Entry := preload("res://scenes/ai/behavior/entry.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")


## An entry in `phase` with its claim queued for the radio; `heard`: the claim has gone out.
func _claimed(heard: bool, phase := "stack") -> Entry:
	var entry := Entry.new()
	entry.state.phase = phase
	entry.radio.say(entry, "claim", { "claim_frame": 0 })
	if heard:
		entry.take_calls()
	return entry


func _steps(entry: Entry) -> Array:
	return entry.take_calls().map(func(c): return c["entry_step"])


func test_an_entry_on_the_air_says_the_step_it_ends_with() -> void:
	for step in [&"abort", &"done"]:
		var entry := _claimed(true)
		entry.end(step)
		assert_array(_steps(entry)).is_equal([String(step)])
		assert_str(entry.state.phase).is_equal("done")


func test_an_entry_never_heard_drops_its_claim_and_says_nothing() -> void:
	for step in [&"abort", &"done"]:
		var entry := _claimed(false)
		entry.end(step)
		assert_array(_steps(entry)).is_empty()
		assert_str(entry.state.phase).is_equal("done")


func test_a_silent_end_leaves_what_is_queued() -> void:
	var entry := _claimed(false)
	entry.end()
	assert_array(_steps(entry)).is_equal(["claim"])
	assert_str(entry.state.phase).is_equal("done")


func test_giving_up_no_running_entry_changes_nothing() -> void:
	var idle := Entry.new()
	idle.end(&"abort")
	assert_str(idle.state.phase).is_equal("")
	assert_array(_steps(idle)).is_empty()
	var over := _claimed(true)
	over.end(&"done")
	_steps(over)
	over.end(&"abort")
	assert_array(_steps(over)).is_empty()


func test_each_phase_reads_as_what_it_is_doing() -> void:
	var rows := [
		["", EntryState.Doing.NONE, "heading for the door", false],
		["approach", EntryState.Doing.APPROACHING, "heading for the door", true],
		["stack", EntryState.Doing.STACKED, "stacked at the door", true],
		["pie", EntryState.Doing.PIE, "slicing the pie", true],
		["bang", EntryState.Doing.BANGING, "throwing a stun in", true],
		["cross", EntryState.Doing.CROSSING, "going in", true],
		["corner", EntryState.Doing.CORNER, "taking a corner", true],
		["clear", EntryState.Doing.CLEARING, "clearing the room", true],
		["cover", EntryState.Doing.COVERING, "covering the doors on", true],
		["rear", EntryState.Doing.REAR, "holding the door", true],
		["done", EntryState.Doing.DONE, "heading for the door", false],
	]
	var state := EntryState.new()
	for row in rows:
		state.phase = row[0]
		assert_int(state.doing()).override_failure_message(row[0]).is_equal(row[1])
		assert_str(state.progress()).is_equal(row[2])
		assert_bool(state.running()).override_failure_message(row[0]).is_equal(row[3])
