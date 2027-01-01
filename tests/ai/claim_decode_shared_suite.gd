extends UnitSuite
## Native unit suite (pure logic) for `StackClaim.decode` asked the same callout again and again, as
## every listener of one radio call does: each asker must get the claim the callout says now, in its
## own copy, with its speaker read afresh, whatever the decoder does to make that cheap. A field
## that arrives in its own type is taken as it is and any other is converted. The expected values
## are written out here, not decoded.

const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")


func test_every_listener_gets_the_claim_and_none_can_change_anothers() -> void:
	var speaker: Node = auto_free(Node.new())
	speaker.name = "Alpha"
	var radioed := _call(speaker, 2)
	var first := StackClaim.decode(radioed)
	assert_dict(first).is_equal(_claim(speaker, 2))
	first["slot"] = 9
	first["step"] = "done"
	first.erase("opening")
	var second := StackClaim.decode(radioed)
	assert_dict(second).is_equal(_claim(speaker, 2))
	second["into"] = "attic"
	assert_dict(StackClaim.decode(radioed)).is_equal(_claim(speaker, 2))


func test_a_callout_changed_since_it_was_read_is_read_as_it_is_now() -> void:
	var speaker: Node = auto_free(Node.new())
	speaker.name = "Alpha"
	var radioed := _call(speaker, 2)
	StackClaim.decode(radioed)
	radioed["slot"] = 3
	assert_dict(StackClaim.decode(radioed)).is_equal(_claim(speaker, 3))


func test_calls_heard_in_turn_by_several_listeners_keep_their_own_claims() -> void:
	var speakers: Array = []
	var calls: Array = []
	for slot in range(1, 41):
		var speaker: Node = auto_free(Node.new())
		speaker.name = "Bravo%d" % slot
		speakers.append(speaker)
		calls.append(_call(speaker, slot))
	for listener in 3:
		for i in calls.size():
			assert_dict(StackClaim.decode(calls[i])).is_equal(_claim(speakers[i], i + 1))


func test_the_speaker_is_read_at_each_ask() -> void:
	var speaker: Node = auto_free(Node.new())
	speaker.name = "Charlie"
	var radioed := _call(speaker, 1)
	StackClaim.decode(radioed)
	speaker.name = "Delta"
	assert_str(str(StackClaim.decode(radioed)["name"])).is_equal("Delta")


func test_a_field_of_another_type_is_converted_and_the_header_left_out() -> void:
	var speaker: Node = auto_free(Node.new())
	speaker.name = "Echo"
	var radioed := _call(speaker, 1)
	radioed["slot"] = 2.0
	radioed["bang"] = 0
	radioed["into"] = &"hall"
	radioed["faction"] = &"invader"
	var claim := StackClaim.decode(radioed)
	var expected := _claim(speaker, 2)
	expected["bang"] = false
	assert_dict(claim).is_equal(expected)
	assert_int(typeof(claim["slot"])).is_equal(TYPE_INT)
	assert_int(typeof(claim["bang"])).is_equal(TYPE_BOOL)
	assert_int(typeof(claim["into"])).is_equal(TYPE_STRING)
	assert_array(claim.keys()).is_equal(expected.keys())


func test_a_call_with_no_entry_step_carries_no_claim() -> void:
	var speaker: Node = auto_free(Node.new())
	var radioed := _call(speaker, 1)
	StackClaim.decode(radioed)
	radioed.erase("entry_step")
	assert_dict(StackClaim.decode(radioed)).is_empty()


## A callout as a speaker at (120, 40) radios it: the header and a few of the claim's fields.
func _call(speaker: Node, slot: int) -> Dictionary:
	return {
		"speaker": speaker, "position": Vector2(120, 40), "status": "moving",
		"opening": "door_1", "into": "hall", "slot": slot, "side": -1, "entry_step": "claim",
		"stuns": 1,
	}


## The claim `_call(speaker, slot)` says: every field, the unsaid ones at their defaults.
func _claim(speaker: Node, slot: int) -> Dictionary:
	return {
		"opening": "door_1", "into": "hall", "slot": slot, "side": -1, "entry_step": "claim",
		"bang": true, "bang_off": false, "stuns": 1, "frags": 0,
		"cleared_room": "", "covering": "",
		"claim_frame": -1, "claim_pos": Vector2(120, 40), "move_up": 0, "pie": false,
		"order_id": "", "order_bang": false, "order_mode": "quiet", "order_hold": false,
		"order_go": false, "order_side": 0, "order_frame": -1, "crossed_frame": -1,
		"join": false, "human": false, "leader": false, "own": false,
		"step": "claim", "id": speaker.get_instance_id(), "name": str(speaker.name),
		"pos": Vector2(120, 40), "age": 0.0,
	}
