extends UnitSuite
## Native unit suite (pure logic) for the squad's typed order (`scenes/ai/perception/
## squad_order.gd`) and its one encoder and decoder (`squad_order_codec.gd`): what the `&"order"`
## event carries (interface 10, `docs/leadership.md` LD5, LD9, LD13, LD15, LD24), that nobody can
## write an order once made, and what a go makes of one held. Beneath the simulation tests of
## `tests/general/squad_*` and `tests/ai/entry/` (ADR-0002): it supplements them, never replaces
## them. The expected keys and values are read off the rules, never worked out the way the code
## does.

const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
const Codec := preload("res://scenes/ai/perception/squad_order_codec.gd")
## The reads an order of `_stack_fields` answers, and what each says.
const STACK_SAYS := {
	"id": "invader_3", "kind": "stack", "frame": 120, "auto": false,
	"opening": "door_840_190", "into": "kitchen", "pos": Vector2(840, 190),
	"stack_at": Vector2(870, 125), "mode": "stun", "wait_go": true, "split": false,
	"bang": true, "room": "", "beyond": "", "go": false, "go_mode": "",
}


## What the squad hands the encoder for a held stun stack clicked beside the back door.
func _stack_fields(leader: Node, to: Array) -> Dictionary:
	return {
		"leader": leader, "faction": &"invader", "to": to, "kind": "stack",
		"opening": "door_840_190", "pos": Vector2(840, 190), "into": "kitchen",
		"stack_at": Vector2(870, 125), "mode": "stun", "wait_go": true,
		"id": "invader_3", "frame": 120,
	}


func _order(fields: Dictionary) -> SquadOrder:
	return Codec.decode(Codec.encode(fields))


## Every read of `order` named in `says`, checked against it.
func _check_reads(order: SquadOrder, says: Dictionary) -> void:
	for read: String in says:
		assert_that(order.call(read)).override_failure_message(
			"%s() says %s, not %s" % [read, str(order.call(read)), str(says[read])],
		).is_equal(says[read])


## Every key of `data` and no other, each with the value `says` gives it.
func _check_posted(data: Dictionary, says: Dictionary) -> void:
	var got := data.keys()
	var want := says.keys()
	got.sort()
	want.sort()
	assert_array(got).override_failure_message(
		"the event's keys are %s, not %s" % [str(got), str(want)],
	).is_equal(want)
	for key: String in want:
		assert_that(data.get(key)).override_failure_message(
			"%s: %s, not %s" % [key, str(data.get(key)), str(says[key])],
		).is_equal(says[key])


func test_a_stack_beside_the_door_is_posted_with_its_side_and_its_bang() -> void:
	var boss: Node = auto_free(Node.new())
	var man: Node = auto_free(Node.new())
	var says := _stack_fields(boss, [man])
	says.merge({ "split": false, "bang": true })
	_check_posted(Codec.encode(_stack_fields(boss, [man])), says)


func test_a_stack_clicked_on_the_opening_is_split_and_a_quiet_one_has_no_bang() -> void:
	var fields := _stack_fields(null, [])
	fields.erase("stack_at")
	fields["mode"] = "quiet"
	var says := fields.duplicate()
	says.merge({ "split": true, "bang": false })
	_check_posted(Codec.encode(fields), says)
	fields["mode"] = "frag"
	assert_bool(Codec.encode(fields)["bang"]).is_true()


func test_a_rally_join_is_neither_split_nor_a_bang() -> void:
	var fields := {
		"leader": null, "faction": &"invader", "to": [], "kind": "stack",
		"opening": "door_840_190", "into": "kitchen", "pos": Vector2(840, 190), "mode": "join",
		"wait_go": false, "id": "invader_4", "frame": 130,
	}
	var says := fields.duplicate()
	says.merge({ "split": false, "bang": false })
	_check_posted(Codec.encode(fields), says)


func test_each_other_kind_is_posted_with_its_own_keys_only() -> void:
	var head := { "leader": null, "faction": &"invader", "to": [], "id": "invader_1", "frame": 7 }
	for own: Dictionary in [
		{ "kind": "defend_room", "room": "kitchen", "pos": Vector2(600, 100) },
		{
			"kind": "ambush", "opening": "door_150_360", "pos": Vector2(150, 360),
			"room": "living_room", "beyond": "",
		},
		{ "kind": "cancel" },
		{ "kind": "go", "opening": "door_840_190", "pos": Vector2(840, 190) },
		{
			"kind": "go", "opening": "door_840_190", "pos": Vector2(840, 190), "mode": "frag",
			"auto": true,
		},
	]:
		var fields := head.merged(own)
		_check_posted(Codec.encode(fields), fields)


func test_the_posted_event_and_its_recipients_are_read_only() -> void:
	var man: Node = auto_free(Node.new())
	var to: Array = [man]
	var data := Codec.encode(_stack_fields(null, to))
	assert_bool(data.is_read_only()).is_true()
	assert_bool((data["to"] as Array).is_read_only()).is_true()
	# The caller's own array stays the caller's, and writing it changes no order.
	assert_bool(to.is_read_only()).is_false()
	to.clear()
	assert_array(data["to"]).is_equal([man])


func test_an_event_is_for_the_members_it_names_on_their_own_side_only() -> void:
	var man: Node = auto_free(Node.new())
	var other: Node = auto_free(Node.new())
	var data := Codec.encode(_stack_fields(null, [man]))
	var invaders := func(side: StringName) -> bool: return side == &"invader"
	var household := func(side: StringName) -> bool: return side == &"household"
	assert_bool(Codec.is_for(data, man, invaders)).is_true()
	assert_bool(Codec.is_for(data, other, invaders)).is_false()
	assert_bool(Codec.is_for(data, man, household)).is_false()


func test_a_go_the_squad_released_itself_says_so() -> void:
	var fields := { "id": "invader_5", "kind": "go", "to": [], "auto": true, "frame": 9 }
	assert_bool(_order(fields).auto()).is_true()


func test_an_order_reads_back_what_was_encoded_and_cannot_be_written() -> void:
	var boss: Node = auto_free(Node.new())
	var man: Node = auto_free(Node.new())
	var order := _order(_stack_fields(boss, [man]))
	_check_reads(order, STACK_SAYS)
	assert_object(order.leader()).is_same(boss)
	assert_array(order.to()).is_equal([man])
	assert_bool(order.to().is_read_only()).is_true()
	var public: Array = (SquadOrder as GDScript).get_script_property_list().filter(
		func(p): return (
			p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not str(p["name"]).begins_with("_")
		),
	)
	assert_array(public).override_failure_message(
		"a public property is a way to write an order: %s" % str(public),
	).is_empty()


func test_an_order_keeps_its_own_copy_of_an_event_it_decodes() -> void:
	var man: Node = auto_free(Node.new())
	var data := {
		"id": "o1", "kind": "defend_room", "faction": &"invader", "to": [man], "room": "kitchen",
		"frame": 3,
	}
	var order := Codec.decode(data)
	data["room"] = "hall"
	(data["to"] as Array).clear()
	assert_str(order.room()).is_equal("kitchen")
	assert_array(order.to()).is_equal([man])


func test_what_an_order_does_not_carry_reads_as_unset() -> void:
	var order := _order({ "id": "invader_2", "kind": "cancel", "to": [], "frame": 1 })
	_check_reads(order, {
		"room": "", "beyond": "", "opening": "", "into": "", "mode": "",
		"pos": Vector2.INF, "stack_at": Vector2.INF, "wait_go": false, "go": false,
		"go_mode": "", "split": false, "bang": false, "is_join": false, "auto": false,
	})
	assert_object(order.leader()).is_null()
	assert_object(Codec.decode({})).is_null()


func test_a_go_makes_a_new_order_and_leaves_the_held_one() -> void:
	var order := _order(_stack_fields(null, []))
	var released := order.released("frag")
	assert_object(released).is_not_same(order)
	var says := STACK_SAYS.duplicate()
	_check_reads(order, says)
	says.merge({ "go": true, "go_mode": "frag" }, true)
	_check_reads(released, says)
	# A later go naming no mode keeps the mode the first named; one that never named any has none.
	assert_str(released.released().go_mode()).is_equal("frag")
	assert_str(order.released().go_mode()).is_equal("")
	assert_bool(order.released().go()).is_true()


func test_only_a_stack_of_mode_join_is_a_join() -> void:
	var fields := _stack_fields(null, [])
	assert_bool(_order(fields).is_join()).is_false()
	fields["mode"] = "join"
	assert_bool(_order(fields).is_join()).is_true()
	fields["kind"] = "defend_room"
	assert_bool(_order(fields).is_join()).is_false()


func test_a_freed_leader_is_read_without_error() -> void:
	var boss := Node.new()
	var order := _order(_stack_fields(boss, []))
	boss.free()
	assert_bool(is_instance_valid(order.leader())).is_false()
	assert_bool(is_instance_valid(order.released().leader())).is_false()
