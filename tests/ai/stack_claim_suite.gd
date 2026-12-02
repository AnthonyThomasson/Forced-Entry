extends UnitSuite
## Native unit suite (pure logic) for the radio half of the stack module
## (`scenes/ai/perception/stack/`): the entry claim's wire format (`StackClaim`, interface 10) and
## the claims a listener keeps (`ClaimLedger`), fed plain callout dicts from the speakers of
## `tests/_ai/stack_radio_probe.gd`; the slot rules a doorway's stack settles them by are
## `tests/ai/door_stack_suite.gd`'s. Beneath the simulation tests of `tests/ai/stack/` and
## `tests/ai/entry/` (ADR-0002): it supplements them, never replaces them. The expected values are
## read off the rules (`docs/tactical-entry.md` E16, E17; `docs/leadership.md` LD7, LD24), never
## worked out the way the code does: a field a claim does not say means what the rule says it means
## (a member that says nothing of its bang never holds a stack back, E17), not what a table holds.

const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
const ClaimLedger := preload("res://scenes/ai/perception/stack/claim_ledger.gd")
const StackRadio := preload("res://tests/_ai/stack_radio_probe.gd")


## A ledger hearing side `faction` from anywhere, its claims current for 6 s.
func _ledger(faction := &"invader") -> RefCounted:
	var ledger := ClaimLedger.new()
	ledger.setup({ "faction": faction, "range": 0.0, "ttl": 6.0 })
	return ledger


func test_a_claim_round_trips_through_the_codec() -> void:
	var fields := {
		"opening": "o_3", "into": "kitchen", "slot": 2, "side": -1, "entry_step": "ready",
		"bang": false, "bang_off": true, "stuns": 1, "frags": 2, "cleared_room": "",
		"covering": "o_5", "claim_frame": 812, "claim_pos": Vector2(40, 60), "move_up": 3,
		"pie": true, "order_id": "7", "order_bang": true, "order_mode": "frag",
		"order_hold": true, "order_go": true, "order_side": 1, "order_frame": 790,
		"crossed_frame": 805, "join": false, "human": false, "leader": true, "own": false,
	}
	var claim := StackClaim.decode(StackRadio.callout(null, StackClaim.encode(fields)))
	for key in fields:
		assert_that(claim[key]).override_failure_message(
			"%s: %s decoded as %s" % [key, str(fields[key]), str(claim[key])],
		).is_equal(fields[key])
	assert_str(claim["step"]).is_equal("ready")
	assert_that(claim["pos"]).is_equal(Vector2(100, 50))


func test_the_encoding_carries_every_entry_field_and_no_header() -> void:
	var wire := StackClaim.encode({ "opening": "o_1", "slot": 1, "entry_step": "claim" })
	for key in [
		"opening", "into", "slot", "side", "entry_step", "bang", "bang_off", "stuns", "frags",
		"cleared_room", "covering", "claim_frame", "claim_pos", "move_up", "pie", "order_id",
		"order_bang", "order_mode", "order_hold", "order_go", "order_side", "order_frame",
		"crossed_frame", "join", "human", "leader", "own",
	]:
		assert_bool(wire.has(key)).override_failure_message("%s is on the wire" % key).is_true()
	for key in ["speaker", "faction", "position", "status", "path", "label", "point"]:
		assert_bool(wire.has(key)).override_failure_message("%s is the header's" % key).is_false()


func test_a_claim_that_says_little_decodes_to_the_rules_defaults() -> void:
	# A puppet's or an old claim: only the doorway, slot, side and step.
	var claim := StackClaim.decode(StackRadio.callout(null, {
		"opening": "o_1", "slot": 2, "side": 1, "entry_step": "claim",
	}, Vector2(30, 70)))
	assert_bool(claim["bang"]).override_failure_message(
		"a member that says nothing of its bang never holds a stack back (E17)",
	).is_true()
	assert_bool(claim["bang_off"]).is_false()
	assert_int(claim["stuns"]).is_equal(0)
	assert_int(claim["frags"]).is_equal(0)
	assert_int(claim["claim_frame"]).override_failure_message("no frame: -1").is_equal(-1)
	assert_that(claim["claim_pos"]).override_failure_message(
		"no spot: where it stands",
	).is_equal(Vector2(30, 70))
	assert_int(claim["move_up"]).is_equal(0)
	assert_bool(claim["pie"]).is_false()
	assert_str(claim["order_id"]).is_equal("")
	assert_str(claim["order_mode"]).override_failure_message("no order: quiet").is_equal("quiet")
	assert_bool(claim["order_go"]).is_false()
	assert_int(claim["order_side"]).is_equal(0)
	assert_int(claim["order_frame"]).override_failure_message("no order's frame: -1").is_equal(-1)
	assert_int(claim["crossed_frame"]).override_failure_message("not crossed: -1").is_equal(-1)
	for key in ["join", "human", "leader", "own"]:
		assert_bool(claim[key]).override_failure_message("%s unsaid is false" % key).is_false()


func test_a_callout_with_no_entry_step_decodes_to_no_claim() -> void:
	assert_dict(StackClaim.decode(StackRadio.callout(null, { "path": "combat/engage" }))).is_empty()


func test_grenade_calls_and_order_progress_leave_a_claim_standing() -> void:
	# G16: "grenade!" and the throws' calls; LD7: an order's progress with no entry step.
	for fields in [
		{ "status": "grenade", "kind": &"frag" },
		{ "status": "frag_out", "kind": &"frag" },
		{ "status": "bang_out", "kind": &"stun" },
		{ "order_id": "4", "order_step": "in_position" },
	]:
		var c := StackRadio.callout(null, fields)
		assert_bool(StackClaim.keeps_claim(c)).override_failure_message(
			"%s keeps the claim" % str(fields),
		).is_true()
		assert_bool(StackClaim.is_claim(c)).is_false()
	# Any other callout is something else the speaker is doing: it is no claim, and keeps none.
	var combat := StackRadio.callout(null, { "path": "combat/engage", "label": "engage" })
	assert_bool(StackClaim.keeps_claim(combat)).is_false()
	assert_bool(StackClaim.is_claim(combat)).is_false()
	# Every entry step is a claim on the wire, its end too.
	for step in ["claim", "ready", "bang", "going_in", "in", "abort", "done"]:
		assert_bool(StackClaim.is_claim(StackRadio.callout(null, { "entry_step": step }))).is_true()


func test_the_ledger_keeps_a_claim_through_a_grenade_call_and_drops_it_on_anything_else() -> void:
	var mate := StackRadio.speaker(self)
	var ledger := _ledger()
	ledger.hear(
		StackRadio.callout(mate, { "opening": "o_1", "slot": 1, "side": 1, "entry_step": "bang" }),
	)
	ledger.hear(StackRadio.callout(mate, { "status": "bang_out", "kind": &"stun" }))
	ledger.hear(StackRadio.callout(mate, { "order_id": "2", "order_step": "in_position" }))
	assert_int(ledger.claims("o_1").size()).override_failure_message(
		"the claim stands through a grenade call and an order's progress",
	).is_equal(1)
	ledger.hear(StackRadio.callout(mate, { "path": "combat/engage", "label": "engage" }))
	assert_array(ledger.claims("o_1")).override_failure_message(
		"a callout about something else drops it",
	).is_empty()


func test_the_ledger_holds_no_ended_claim_nor_a_dead_speakers() -> void:
	var gone := StackRadio.speaker(self)
	var dead := StackRadio.speaker(self)
	var mate := StackRadio.speaker(self)
	var ledger := _ledger()
	ledger.hear(StackRadio.callout(gone, { "opening": "o_1", "slot": 1, "entry_step": "claim" }))
	ledger.hear(StackRadio.callout(gone, { "opening": "o_1", "slot": 1, "entry_step": "abort" }))
	ledger.hear(StackRadio.callout(dead, { "opening": "o_1", "slot": 2, "entry_step": "claim" }))
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 3, "entry_step": "claim" }))
	dead.health.is_dead = true
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 3, "entry_step": "ready" }))
	var slots: Array = ledger.claims("o_1").map(func(c): return c["slot"])
	assert_array(slots).override_failure_message(
		"only the live member's claim (an abort ends one; a dead speaker holds none): %s"
			% str(slots),
	).is_equal([3])


func test_the_ledger_hears_its_own_side_within_range_and_never_its_listener() -> void:
	var me := StackRadio.speaker(self)
	var near := StackRadio.speaker(self)
	var far := StackRadio.speaker(self)
	var foe := StackRadio.speaker(self)
	var ledger := ClaimLedger.new()
	ledger.setup({ "faction": &"invader", "range": 500.0, "ttl": 6.0, "listener": me })
	var at := Vector2.ZERO
	var claim := { "opening": "o_1", "entry_step": "claim" }
	ledger.hear(StackRadio.callout(me, claim.merged({ "slot": 1 }), Vector2(10, 0)), at)
	ledger.hear(StackRadio.callout(near, claim.merged({ "slot": 2 }), Vector2(400, 0)), at)
	ledger.hear(StackRadio.callout(far, claim.merged({ "slot": 3 }), Vector2(600, 0)), at)
	ledger.hear(
		StackRadio.callout(foe, claim.merged({ "slot": 4 }), Vector2(20, 0), &"household"),
		at,
	)
	var slots: Array = ledger.claims("o_1").map(func(c): return c["slot"])
	assert_array(slots).override_failure_message(
		"the ally within range only: %s" % str(slots),
	).is_equal([2])


func test_the_claims_and_stack_laid_stand_across_frames_until_a_claim_comes_or_goes() -> void:
	# The ledger lays a doorway's claims and stack once, not every frame: the same list and the same
	# stack are handed back while nothing is heard and nothing lapses, a claim heard lays them
	# again, and `age` stays what it says (seconds since the claim was heard).
	var mate := StackRadio.speaker(self)
	var other := StackRadio.speaker(self)
	var ledger := _ledger()
	var geometry := { "into": "hall", "id": "o_1" }
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 1, "entry_step": "claim" }))
	var first: Array = ledger.claims("o_1")
	var stack: RefCounted = ledger.stack("o_1", geometry)
	var age: float = first[0]["age"]
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(is_same(ledger.claims("o_1"), first)).override_failure_message(
		"the same claims after frames with nothing heard",
	).is_true()
	assert_bool(is_same(ledger.stack("o_1", geometry), stack)).override_failure_message(
		"the same stack after frames with nothing heard",
	).is_true()
	assert_float(first[0]["age"]).override_failure_message(
		"the age moves on with the frames: %f then %f" % [age, first[0]["age"]],
	).is_greater(age)
	var relaid: RefCounted = ledger.stack("o_1", { "into": "hall", "id": "o_1" })
	assert_bool(is_same(relaid, stack)).override_failure_message(
		"a geometry laid again is another stack",
	).is_false()
	ledger.hear(StackRadio.callout(other, { "opening": "o_1", "slot": 2, "entry_step": "claim" }))
	assert_array(ledger.claims("o_1")).override_failure_message(
		"a claim heard is laid in",
	).has_size(2)
	assert_bool(is_same(ledger.stack("o_1", geometry), stack)).is_false()


func test_a_claim_that_lapses_leaves_the_laid_claims_and_stack_laid_again() -> void:
	# A claim past its ttl is dropped on a later frame: the list is empty and the stack is another
	# object (what was laid went with the claim), never the one laid while it stood.
	var mate := StackRadio.speaker(self)
	var ledger := ClaimLedger.new()
	ledger.setup({ "faction": &"invader", "range": 0.0, "ttl": 0.05 })
	var geometry := { "into": "hall", "id": "o_1" }
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 1, "entry_step": "claim" }))
	assert_array(ledger.claims("o_1")).has_size(1)
	var stack: RefCounted = ledger.stack("o_1", geometry)
	for _i in 12:
		await get_tree().physics_frame
	assert_array(ledger.claims("o_1")).override_failure_message(
		"a claim past its ttl is no claim",
	).is_empty()
	assert_bool(is_same(ledger.stack("o_1", geometry), stack)).override_failure_message(
		"the stack laid for the claim is not the one handed back after it lapsed",
	).is_false()
	assert_array(ledger.stack("o_1", geometry).team).is_empty()


func test_a_speaker_freed_or_dead_is_dropped_the_next_frame_and_the_stack_laid_again() -> void:
	var mate := StackRadio.speaker(self)
	var gone: Node = auto_free(StackRadio.Speaker.new())
	add_child(gone)
	var ledger := _ledger()
	var geometry := { "into": "hall", "id": "o_1" }
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 1, "entry_step": "claim" }))
	ledger.hear(StackRadio.callout(gone, { "opening": "o_1", "slot": 2, "entry_step": "claim" }))
	assert_array(ledger.claims("o_1")).has_size(2)
	var stack: RefCounted = ledger.stack("o_1", geometry)
	await get_tree().physics_frame
	mate.health.is_dead = true
	await get_tree().physics_frame
	var slots: Array = ledger.claims("o_1").map(func(c): return c["slot"])
	assert_array(slots).override_failure_message(
		"a dead speaker's claim goes at the next frame: %s" % str(slots),
	).is_equal([2])
	var laid: RefCounted = ledger.stack("o_1", geometry)
	assert_bool(is_same(laid, stack)).override_failure_message(
		"the stack is laid again without the dead speaker's claim",
	).is_false()
	assert_int(laid.team.size()).is_equal(1)
	gone.free()
	await get_tree().physics_frame
	assert_array(ledger.claims("o_1")).override_failure_message(
		"a freed speaker's claim goes at the next frame",
	).is_empty()
	assert_bool(is_same(ledger.stack("o_1", geometry), laid)).is_false()
	assert_int(ledger.stack("o_1", geometry).team.size()).is_equal(0)


func test_setup_lays_the_claims_and_stack_again() -> void:
	var mate := StackRadio.speaker(self)
	var ledger := _ledger()
	var geometry := { "into": "hall", "id": "o_1" }
	ledger.hear(StackRadio.callout(mate, { "opening": "o_1", "slot": 1, "entry_step": "claim" }))
	var claims: Array = ledger.claims("o_1")
	var stack: RefCounted = ledger.stack("o_1", geometry)
	ledger.setup({ "ttl": 9.0 })
	assert_bool(is_same(ledger.claims("o_1"), claims)).override_failure_message(
		"a setup lays the claims again",
	).is_false()
	assert_array(ledger.claims("o_1")).has_size(1)
	assert_bool(is_same(ledger.stack("o_1", geometry), stack)).override_failure_message(
		"a setup lays the stack again",
	).is_false()


func test_a_member_is_crossing_from_its_going_in_on() -> void:
	# E6, D14: crossing is `going_in` or a through step; waiting in the stack or done is not.
	for step in ["going_in", "in", "clear", "cover", "rear"]:
		assert_bool(StackClaim.crossing(step)).override_failure_message(step).is_true()
	for step in ["", "claim", "ready", "bang", "abort", "done"]:
		assert_bool(StackClaim.crossing(step)).override_failure_message(step).is_false()


func test_a_doorway_is_stacking_while_a_member_is_on_its_bang() -> void:
	# E17: the member throwing the stun is still on its way in; so is one in its slot for it.
	assert_bool(StackClaim.stacking("bang")).is_true()
	assert_bool(StackClaim.in_slot("bang")).is_true()
	for step in ["claim", "ready", "going_in"]:
		assert_bool(StackClaim.stacking(step)).override_failure_message(step).is_true()
	for step in ["in", "clear", "cover", "rear", "abort", "done"]:
		assert_bool(StackClaim.stacking(step)).override_failure_message(step).is_false()
	var mate := StackRadio.speaker(self)
	var ledger := _ledger()
	ledger.hear(StackRadio.callout(mate, {
		"opening": "o_2", "into": "hall", "slot": 1, "side": 1, "entry_step": "bang",
	}))
	assert_array(ledger.openings_stacking()).is_equal([{ "opening": "o_2", "into": "hall" }])


func test_a_stack_forming_goes_into_the_room_its_stacking_claims_name() -> void:
	# E16, LD18: the room a doorway's stack goes into is the one the stack forming there names, not
	# one a member left from an earlier entry through it still holds (a `cover` on a lower slot).
	var earlier := StackRadio.speaker(self)
	var mate := StackRadio.speaker(self)
	var ledger := _ledger()
	ledger.hear(StackRadio.callout(earlier, {
		"opening": "o_2", "into": "kitchen", "slot": 1, "side": 1, "entry_step": "cover",
	}))
	assert_array(ledger.openings_stacking()).override_failure_message(
		"premise: a doorway with nobody stacking at it is not one a stack forms at",
	).is_empty()
	ledger.hear(StackRadio.callout(mate, {
		"opening": "o_2", "into": "hall", "slot": 2, "side": 1, "entry_step": "claim",
	}))
	assert_array(ledger.openings_stacking()).override_failure_message(
		"the stack forming goes into the hall: %s" % str(ledger.openings_stacking()),
	).is_equal([{ "opening": "o_2", "into": "hall" }])


func test_one_join_rule_reads_orders_leaf_params_and_claims() -> void:
	# LD24: a rally's join is a `stack` order of mode `join`; its leaf params and its claims say
	# `join`.
	assert_bool(StackClaim.is_join({ "kind": "stack", "mode": "join", "opening": "o_1" })).is_true()
	assert_bool(StackClaim.is_join({ "kind": "stack", "mode": "stun" })).is_false()
	assert_bool(StackClaim.is_join({ "kind": "defend_room", "mode": "join" })).is_false()
	assert_bool(StackClaim.is_join({ "opening": "o_1", "join": true, "order_id": "3" })).is_true()
	var ordered := { "opening": "o_1", "order_id": "3", "mode": "quiet" }
	assert_bool(StackClaim.is_join(ordered)).is_false()
	var join := StackClaim.decode(StackRadio.callout(null, StackClaim.encode({
		"opening": "o_1", "entry_step": "claim", "join": true,
	})))
	assert_bool(StackClaim.is_join(join)).is_true()


func test_a_claims_order_fields_say_the_order_or_the_held_join_it_stacks_under() -> void:
	# LD9, LD13, LD14, D10, D30, D38: an ordered member's claim says its whole order; a join held
	# for its human leader's go says the rally (its frame), its hold, its go and the go's mode, and
	# no order id; any other member says only whether it is a join, and that it latched a go.
	var order := {
		"id": "3", "join": false, "bang": true, "mode": "frag", "hold": true, "go": false,
		"side": -1, "frame": 40,
	}
	assert_that(StackClaim.order_terms(order)).is_equal({
		"join": false, "order_id": "3", "order_bang": true, "order_mode": "frag",
		"order_hold": true, "order_go": false, "order_side": -1, "order_frame": 40,
	})
	var held_join := { "join": true, "mode": "stun", "hold": true, "go": true, "frame": 40 }
	assert_that(StackClaim.order_terms(held_join)).is_equal({
		"join": true, "order_hold": true, "order_go": true, "order_mode": "stun",
		"order_frame": 40,
	})
	assert_that(StackClaim.order_terms({ "join": true, "mode": "join" })).is_equal(
		{ "join": true },
	)
	assert_that(StackClaim.order_terms({ "go": true })).is_equal(
		{ "join": false, "order_go": true },
	)
