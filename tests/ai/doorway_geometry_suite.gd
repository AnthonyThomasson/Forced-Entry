extends UnitSuite
## Native unit suite (pure logic) for the typed doorway geometry (`agent_entry.gd` `geometry`,
## #319): a doorway or room nobody has is null, not an empty geometry, and a laid geometry is read
## only, its lists and theirs too. What a whole house's geometry holds is pinned by
## `ai/entry/doorway_geometry_capture`; beneath the simulation tests of `tests/ai/entry/`
## (ADR-0002): it supplements them, never replaces them.

const AgentEntry := preload("res://scenes/ai/perception/agent_entry.gd")
const DoorwayBuilder := preload("res://tests/_ai/doorway_builder.gd")
const StackGround := preload("res://scenes/ai/perception/stack_ground.gd")
## The doorway between the two rooms below (`HouseRooms.opening_id`).
const DOOR := "door_200_100"


## A geometry over two rooms side by side and the doorway between them, on no navigation map.
func _entry() -> AgentEntry:
	var entry := AgentEntry.new()
	entry.set_house(
		[{ "pos": Vector2(200, 100), "width": 80.0, "rooms": ["left", "right"] }],
		[
			{ "key": "left", "type": "hall", "rect": Rect2(0, 0, 200, 200) },
			{ "key": "right", "type": "hall", "rect": Rect2(200, 0, 200, 200) },
		],
	)
	return entry


func test_an_unknown_doorway_or_room_gives_null() -> void:
	for asked: Array in [["door_9_9", "right"], [DOOR, "attic"]]:
		var got: Variant = _entry().geometry(asked[0], asked[1], RID(), null)
		assert_bool(got == null).override_failure_message(
			"%s into %s is no way in, so null (got %s)" % [asked[0], asked[1], got],
		).is_true()


func test_a_way_in_has_no_public_field_to_write() -> void:
	var way: Variant = _entry().geometry(DOOR, "right", RID(), null)
	assert_bool(way is RefCounted).override_failure_message(
		"the geometry is a typed object, not a dictionary anyone can write: %s" % [way],
	).is_true()
	if not way is RefCounted:
		return
	var writers: Array = []
	for held: RefCounted in [way, way.ground()]:
		var script := held.get_script() as GDScript
		writers.append_array(script.get_script_property_list().filter(
			func(p: Dictionary) -> bool: return (
				p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not str(p["name"]).begins_with("_")
			),
		).map(func(p: Dictionary) -> String: return p["name"]))
		writers.append_array(script.get_script_method_list().map(
			func(m: Dictionary) -> String: return m["name"],
		).filter(func(n: String) -> bool: return n.begins_with("set")))
	assert_array(writers).is_empty()


func test_a_way_ins_lists_and_theirs_cannot_be_written() -> void:
	var way: Variant = _entry().geometry(DOOR, "right", RID(), null)
	assert_bool(way is RefCounted).override_failure_message(
		"the geometry is a typed object, not a dictionary anyone can write",
	).is_true()
	if not way is RefCounted:
		return
	var writable: Array = []
	_find_writable(way.corners(), "corners", writable)
	_find_writable(way.pie(), "pie", writable)
	_find_writable(way.lookouts(), "lookouts", writable)
	var ground: RefCounted = way.ground()
	_find_writable(ground.files(), "files", writable)
	_find_writable(ground.row1(), "row1", writable)
	_find_writable(ground.slots(), "slots", writable)
	_find_writable(ground.seq(), "seq", writable)
	_find_writable(ground.views_lays(), "views_lays", writable)
	assert_array(writable).override_failure_message(
		"writable: %s" % ", ".join(writable),
	).is_empty()


func test_a_laid_grounds_lists_take_no_write_and_leave_the_givers_alone() -> void:
	# What only a ground laid on a baked map holds (its overflow and a `views` way's layouts), and
	# the rows inside them.
	var spot := { "point": Vector2(1, 2), "row": 1, "side": 1, "lat": 20.0 }
	var given := {
		"corners": [{ "pos": Vector2.ZERO, "near": true, "side": 1, "hard": false }],
		"seq": [{ "point": Vector2(0, 120), "row": 1 }],
		"views_lays": { 1: [[spot]], -1: [[spot]] },
	}
	var way := DoorwayBuilder.way(given)
	var writable: Array = []
	_find_writable(way.corners(), "corners", writable)
	_find_writable(way.ground().seq(), "seq", writable)
	_find_writable(way.ground().views_lays(), "views_lays", writable)
	_find_writable(way.ground().views_layout(1, 1), "views_layout", writable)
	assert_array(writable).override_failure_message(
		"writable: %s" % ", ".join(writable),
	).is_empty()
	given["seq"].clear()
	assert_array(way.ground().seq()).has_size(1)


func test_a_ground_never_laid_reads_as_no_slot_cap_no_tail_and_no_stack_room() -> void:
	# A way in read before its map is baked: its first rows only, so every slot is against the wall,
	# none is a tail, the stack's room is the open and no depth of it bounds a walk.
	var way := DoorwayBuilder.way({ "pos": Vector2(200, 100) })
	var ground := way.ground()
	assert_bool(ground.laid()).is_false()
	assert_bool(ground.capped()).is_false()
	assert_int(ground.wall_n()).is_equal(6)
	assert_int(ground.tail_from()).is_greater(6)
	assert_str(ground.kind()).is_equal("wall")
	assert_str(ground.from()).is_empty()
	assert_bool(ground.from_room() == Rect2()).is_true()
	assert_bool(ground.from_depth() == INF).is_true()
	assert_int(way.capacity()).is_greater_equal(6)


func test_a_field_no_read_knows_is_an_error() -> void:
	# A misspelt field would otherwise read as its default. The errors are taken off the log here,
	# so they do not fail the case.
	TestBatch.poll_strays()
	DoorwayBuilder.way({ "pos": Vector2.ZERO, "widht": 40.0 })
	StackGround.new({ "wal_n": 2 })
	var logged: Array = TestBatch.watch().poll(true).map(
		func(e: Dictionary) -> String: return e["message"],
	)
	assert_int(logged.size()).override_failure_message("logged: %s" % [logged]).is_equal(2)
	if logged.size() == 2:
		assert_str(logged[0]).contains("'widht'")
		assert_str(logged[1]).contains("'wal_n'")


## Add to `out` the path of every array or dictionary at or under `value` that takes a write.
func _find_writable(value: Variant, path: String, out: Array) -> void:
	var keys: Array = []
	if value is Array:
		keys = range((value as Array).size())
	elif value is Dictionary:
		keys = (value as Dictionary).keys()
	else:
		return
	if not value.is_read_only():
		out.append(path)
	for key: Variant in keys:
		_find_writable(value[key], "%s[%s]" % [path, key], out)
