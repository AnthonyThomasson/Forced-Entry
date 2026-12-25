extends UnitSuite
## Native unit suite (pure logic): the decision planner's POLICY (#314), where a walk starts and
## which nodes it offers, as an NPC's tuning and its following give it. The pins that build each
## preset's NPC as a match does (its scene in the tree, so its controller sets the planner up) were
## written against the goal controller's own rules before they moved into the planner, and are green
## on both sides of the move; the policy is read only through `entry_for` and the walk's
## `debug_state`, never off the planner's fields. The tests that make a planner by hand
## (`setup(decision, perception)`, no controller) need the new `setup`.
##
## The rules (`docs/leadership.md` LD6, LD20): the tuning's `entry_rules` first (under fire or
## engaged, straight to COMBAT), then an order (`ordered`, ORDER) unless the tuning has its own
## rule for it, then, while `pursue_hostiles`, a known hostile (COMBAT) with IDLE never offered,
## then, for a follower, `follows` (FOLLOW) with INVESTIGATE, SEARCH and IDLE never offered. A rule
## the tuning already has for a fact is kept. The policy is fixed between decisions: what the
## controller refreshes at a claimed decision (`_apply_config`) is the only thing that moves it.

const NPCS := {
	"npc": "res://scenes/ai/npc.tscn",
	"npc_defender": "res://scenes/ai/npc_defender.tscn",
	"npc_invader": "res://scenes/ai/npc_invader.tscn",
}
## The facts a start node is read from, in the order the sweep counts through them (bit by bit).
const FACTS: Array[String] = ["under_fire", "engaged", "ordered", "hostile_known", "follows"]
const DecisionPlanner := preload("res://scenes/ai/decision/decision_planner.gd")
## The ORDER node's one option, as the snapshot's `order` group offers it.
const ORDER_OPTION := {
	"id": "order", "label": "ORDER", "desc": "Do as your leader says", "params": {},
}


func before_test() -> void:
	super.before_test()
	StaticLedger.override(DecisionStub, &"active", true)
	StaticLedger.override(DecisionStub, &"rules", [])
	StaticLedger.override(DecisionStub, &"requests", [])


## The preset at `path` in the tree (as a match builds it, its controller wires its AI in `_ready`):
## its controller. Its body is left idle, so only what a test calls runs.
func _controller(path: String) -> Node:
	var npc: Node = auto_free((load(path) as PackedScene).instantiate())
	add_child(npc)
	npc.process_mode = Node.PROCESS_MODE_DISABLED
	return npc.get_node("GoalController")


func _planner(controller: Node) -> Node:
	return controller.get("_job").planner


func _decision(controller: Node) -> NpcDecisionTuning:
	return controller.get("tuning").decision


## Make the controller's NPC a follower of a leader, as the squad's read does each tick.
func _follow(controller: Node) -> void:
	var squad: LeaderSquad = auto_free(LeaderSquad.new())
	squad.lead = auto_free(Node2D.new())
	controller.squad = squad
	controller.get("_perception").follows = true


## What the controller does at each claimed decision.
func _claim(controller: Node) -> void:
	controller.call("_apply_config")


## The start node `entry_for` gives `controller`'s planner for the facts that hold in `mask` (bit i:
## `FACTS[i]`); every other fact is false.
func _start(controller: Node, mask: int) -> StringName:
	var facts := {}
	for i in FACTS.size():
		facts[FACTS[i]] = (mask >> i) & 1 == 1
	return _planner(controller).entry_for(facts)


## The start node for the one fact `fact` holding.
func _start_of(controller: Node, fact: String) -> StringName:
	return _planner(controller).entry_for({ fact: true })


## What the rules above give for the facts in `mask`, for an NPC that does or does not pursue
## hostiles and does or does not follow.
func _expected(mask: int, pursuing: bool, following: bool) -> StringName:
	var held := func(fact: String) -> bool: return (mask >> FACTS.find(fact)) & 1 == 1
	if held.call("under_fire") or held.call("engaged"):
		return &"combat"
	if held.call("ordered"):
		return &"order"
	if pursuing and held.call("hostile_known"):
		return &"combat"
	if following and held.call("follows"):
		return &"follow"
	return &"root"


## Every mix of the five facts, the start node `entry_for` gives, against the rules, for each
## preset in the mode `mode` puts its NPC in: the mismatches, each as text.
func _sweep(mode: Callable, pursuing: bool, following: bool) -> Array:
	var wrong := []
	for preset: String in NPCS:
		var controller := _controller(NPCS[preset])
		mode.call(controller)
		_claim(controller)
		wrong.append_array(_mismatches(preset, controller, pursuing, following))
	return wrong


## `controller`'s start node for every mix of the facts against the rules: the mismatches.
func _mismatches(preset: String, controller: Node, pursuing: bool, following: bool) -> Array:
	var wrong := []
	for mask in 1 << FACTS.size():
		var got := _start(controller, mask)
		var want := _expected(mask, pursuing, following)
		if got != want:
			wrong.append("%s facts %s: started %s, wanted %s"
					% [preset, _held_names(mask), got, want])
	return wrong


## Make `controller`'s NPC one that does not hunt hostiles.
func _rest(controller: Node) -> void:
	_decision(controller).pursue_hostiles = false


## Make it a follower that does not hunt hostiles.
func _rest_and_follow(controller: Node) -> void:
	_rest(controller)
	_follow(controller)


func _held_names(mask: int) -> Array:
	return FACTS.filter(func(f: String) -> bool: return (mask >> FACTS.find(f)) & 1 == 1)


func test_a_plain_npc_of_each_preset_starts_by_the_rules_for_every_mix_of_facts() -> void:
	var wrong := _sweep(func(_c: Node) -> void: pass, true, false)
	assert_array(wrong).is_empty()


func test_a_follower_of_each_preset_starts_by_the_rules_for_every_mix_of_facts() -> void:
	var wrong := _sweep(_follow, true, true)
	assert_array(wrong).is_empty()


func test_an_npc_that_does_not_pursue_starts_by_the_rules_for_every_mix_of_facts() -> void:
	var wrong := _sweep(_rest, false, false)
	assert_array(wrong).is_empty()


func test_a_follower_that_does_not_pursue_follows_after_the_order_and_never_for_a_hostile() -> void:
	var wrong := _sweep(_rest_and_follow, false, true)
	assert_array(wrong).is_empty()


func test_the_start_nodes_the_rules_name_one_by_one() -> void:
	for preset: String in NPCS:
		var plain := _controller(NPCS[preset])
		assert_str(str(_start_of(plain, "under_fire"))).is_equal("combat")
		assert_str(str(_start_of(plain, "engaged"))).is_equal("combat")
		assert_str(str(_start_of(plain, "ordered"))).is_equal("order")
		assert_str(str(_start_of(plain, "hostile_known"))).is_equal("combat")
		assert_str(str(_start_of(plain, "follows"))).is_equal("root")
		assert_str(str(_start(plain, 0))).is_equal("root")
		var follower := _controller(NPCS[preset])
		_follow(follower)
		_claim(follower)
		assert_str(str(_start_of(follower, "follows"))).is_equal("follow")
		assert_str(str(_planner(follower).entry_for({ "follows": true, "hostile_known": true })))\
				.is_equal("combat")
		assert_str(str(_planner(follower).entry_for({ "follows": true, "ordered": true })))\
				.is_equal("order")
		var idle := _controller(NPCS[preset])
		_decision(idle).pursue_hostiles = false
		_claim(idle)
		assert_str(str(_start_of(idle, "hostile_known"))).is_equal("root")


func test_a_rule_the_tuning_has_for_a_fact_is_kept_whichever_way_its_key_is_written() -> void:
	for key_text: bool in [false, true]:
		var rules := {}
		for fact in ["ordered", "hostile_known", "follows"]:
			rules[fact if key_text else StringName(fact)] = &"reload_quiet"
		var controller := _controller(NPCS["npc"])
		_decision(controller).entry_rules = rules
		_follow(controller)
		_claim(controller)
		for fact in ["ordered", "hostile_known", "follows"]:
			assert_str(str(_start_of(controller, fact)))\
					.override_failure_message("%s, keys as text: %s" % [fact, key_text])\
					.is_equal("reload_quiet")


func test_the_tunings_rules_come_first_then_the_order_then_the_hostile_then_the_follow() -> void:
	var controller := _controller(NPCS["npc"])
	_decision(controller).entry_rules = {
		&"hostile_known": &"reload_quiet", &"under_fire": &"combat",
	}
	_follow(controller)
	_claim(controller)
	var planner := _planner(controller)
	assert_str(str(planner.entry_for({ "ordered": true, "hostile_known": true })))\
			.is_equal("reload_quiet")
	assert_str(str(planner.entry_for({ "under_fire": true, "ordered": true })))\
			.is_equal("combat")
	assert_str(str(planner.entry_for({ "hostile_known": true, "follows": true })))\
			.is_equal("reload_quiet")
	assert_str(str(planner.entry_for({ "ordered": true, "follows": true }))).is_equal("order")
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("follow")


func test_a_node_the_tuning_disables_is_never_a_start() -> void:
	var controller := _controller(NPCS["npc"])
	_decision(controller).disabled_nodes = [&"combat", &"order"]
	_claim(controller)
	for fact in ["under_fire", "engaged", "ordered", "hostile_known"]:
		assert_str(str(_start_of(controller, fact)))\
				.override_failure_message("fact %s" % fact).is_equal("root")


func test_pursuing_hostiles_never_offers_idle_and_a_follower_never_offers_the_chores() -> void:
	for id in [&"idle", &"investigate", &"search"]:
		var rules := { &"under_fire": id }
		var plain := _controller(NPCS["npc"])
		_decision(plain).entry_rules = rules
		_claim(plain)
		var wanted_plain: StringName = &"root" if id == &"idle" else id
		assert_str(str(_start_of(plain, "under_fire")))\
				.override_failure_message("plain, %s" % id).is_equal(str(wanted_plain))
		var resting := _controller(NPCS["npc"])
		_decision(resting).entry_rules = rules
		_decision(resting).pursue_hostiles = false
		_claim(resting)
		assert_str(str(_start_of(resting, "under_fire")))\
				.override_failure_message("not pursuing, %s" % id).is_equal(str(id))
		var follower := _controller(NPCS["npc"])
		_decision(follower).entry_rules = rules
		_decision(follower).pursue_hostiles = false
		_follow(follower)
		_claim(follower)
		assert_str(str(_start_of(follower, "under_fire")))\
				.override_failure_message("follower, %s" % id).is_equal("root")


func test_the_tunings_own_disabled_nodes_stay_off_for_a_follower_and_a_hunter() -> void:
	var controller := _controller(NPCS["npc"])
	_decision(controller).disabled_nodes = [&"order"]
	_decision(controller).entry_rules = { &"under_fire": &"search" }
	_follow(controller)
	_claim(controller)
	assert_str(str(_start_of(controller, "ordered"))).is_equal("root")
	assert_str(str(_start_of(controller, "under_fire"))).is_equal("root")


func test_the_policy_is_fixed_until_the_next_claimed_decision() -> void:
	for preset: String in NPCS:
		var controller := _controller(NPCS[preset])
		var planner := _planner(controller)
		assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("combat")
		_decision(controller).pursue_hostiles = false
		assert_str(str(planner.entry_for({ "hostile_known": true })))\
				.override_failure_message("%s: retuned, not yet claimed" % preset)\
				.is_equal("combat")
		_claim(controller)
		assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("root")
		assert_str(str(planner.entry_for({ "follows": true }))).is_equal("root")
		_follow(controller)
		assert_str(str(planner.entry_for({ "follows": true })))\
				.override_failure_message("%s: following, not yet claimed" % preset)\
				.is_equal("root")
		_claim(controller)
		assert_str(str(planner.entry_for({ "follows": true }))).is_equal("follow")
		_decision(controller).entry_rules = { &"under_fire": &"order" }
		assert_str(str(planner.entry_for({ "under_fire": true }))).is_equal("combat")
		_claim(controller)
		assert_str(str(planner.entry_for({ "under_fire": true }))).is_equal("order")


func test_a_level_with_one_option_is_taken_unasked_unless_the_tuning_says_ask() -> void:
	for skip: bool in [true, false]:
		var controller := _controller(NPCS["npc"])
		_decision(controller).skip_single_option = skip
		_claim(controller)
		var levels := await _walk_order(controller)
		assert_int(levels.size()).override_failure_message("skip %s" % skip).is_equal(1)
		assert_bool(levels[0]["auto"]).override_failure_message("skip %s" % skip).is_equal(skip)


func test_a_single_option_level_follows_the_tuning_at_the_next_claim_not_at_once() -> void:
	var controller := _controller(NPCS["npc"])
	_decision(controller).skip_single_option = false
	var levels := await _walk_order(controller)
	assert_bool(levels[0]["auto"]).is_true()
	_claim(controller)
	levels = await _walk_order(controller)
	assert_bool(levels[0]["auto"]).is_false()


## The planner of `controller` walked once from the entry its rules give an ordered NPC, over a
## hand-made snapshot that holds the order: the walk's levels. The NPC's own reads of the walk are
## cut, its body being idle.
func _walk_order(controller: Node) -> Array:
	var planner := _planner(controller)
	planner.driven = false
	for connection in planner.decided.get_connections():
		planner.decided.disconnect(connection["callable"])
	for connection in planner.failed.get_connections():
		planner.failed.disconnect(connection["callable"])
	var snap := Snapshot.new({
		"facts": { "ordered": true },
		"sections": {},
		"sections_per_target": {},
		"options": { "order": { "summary": "an order", "options": [ORDER_OPTION] } },
		"gun": "pistol",
	})
	planner.begin(snap, false)
	for i in 30:
		if not planner.is_pending():
			break
		await get_tree().physics_frame
	assert_bool(planner.is_pending()).is_false()
	assert_str(planner.debug_state()["entry"]).is_equal("order")
	return planner.debug_state()["levels"].duplicate(true)


## A planner made by hand, with no controller (`setup(decision, null)`), over the default tuning
## `tuning` hands back as `[planner, decision]`; `mutate` may retune the decision first.
func _by_hand(perception: Node = null, mutate := Callable()) -> Array:
	var hub := NpcTuning.defaults()
	add_child(auto_free(hub))
	if mutate.is_valid():
		mutate.call(hub.decision)
	var planner: Node = auto_free(DecisionPlanner.new())
	add_child(planner)
	planner.setup(hub.decision, perception)
	return [planner, hub.decision]


func test_a_planner_set_up_by_hand_starts_by_the_tunings_rules() -> void:
	var planner: Node = _by_hand()[0]
	assert_str(str(planner.entry_for({ "under_fire": true }))).is_equal("combat")
	assert_str(str(planner.entry_for({ "engaged": true }))).is_equal("combat")
	assert_str(str(planner.entry_for({ "ordered": true }))).is_equal("order")
	assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("combat")
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("root")
	assert_str(str(planner.entry_for({}))).is_equal("root")


func test_a_planner_set_up_by_hand_takes_a_retuned_policy() -> void:
	var planner: Node = _by_hand(null, func(d: NpcDecisionTuning) -> void:
		d.pursue_hostiles = false
		d.disabled_nodes = [&"order"]
		d.entry_rules = { &"engaged": &"reload_quiet" })[0]
	assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("root")
	assert_str(str(planner.entry_for({ "ordered": true }))).is_equal("root")
	assert_str(str(planner.entry_for({ "engaged": true }))).is_equal("reload_quiet")
	assert_str(str(planner.entry_for({ "under_fire": true }))).is_equal("root")


func test_a_planner_set_up_by_hand_is_not_a_follower() -> void:
	var planner: Node = _by_hand(null)[0]
	planner.apply_config()
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("root")


func test_a_planner_follows_when_the_perception_it_was_set_up_with_does() -> void:
	var perception: FollowingPerception = auto_free(FollowingPerception.new())
	perception.follows = true
	var planner: Node = _by_hand(perception)[0]
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("follow")
	assert_str(str(planner.entry_for({ "hostile_known": true, "follows": true })))\
			.is_equal("combat")


func test_a_planner_reads_the_perception_and_the_tuning_again_only_at_apply_config() -> void:
	var perception: FollowingPerception = auto_free(FollowingPerception.new())
	var made := _by_hand(perception)
	var planner: Node = made[0]
	var decision: NpcDecisionTuning = made[1]
	perception.follows = true
	decision.pursue_hostiles = false
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("root")
	assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("combat")
	planner.apply_config()
	assert_str(str(planner.entry_for({ "follows": true }))).is_equal("follow")
	assert_str(str(planner.entry_for({ "hostile_known": true }))).is_equal("root")


func test_a_planner_bakes_the_tunings_node_overrides_in_at_setup() -> void:
	var planner: Node = _by_hand(null, func(d: NpcDecisionTuning) -> void:
		d.node_overrides = { &"flank": { "label": "SIDESTEP" }, "combat": { "label": "FIGHT" } })[0]
	assert_str(planner.label_of(&"flank")).is_equal("SIDESTEP")
	assert_str(planner.label_of(&"combat")).is_equal("FIGHT")
	assert_str(planner.label_of(&"order")).is_equal("ORDER")


## A perception stand-in: only whether the NPC follows its leader.
class FollowingPerception:
	extends Node
	var follows := false


## A squad stand-in: only the leader a follower keeps with.
class LeaderSquad:
	extends Node
	var lead: Node2D


	func leader() -> Node:
		return lead
