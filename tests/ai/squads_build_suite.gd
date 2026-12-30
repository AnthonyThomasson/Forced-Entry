extends UnitSuite
## Native unit suite: `Squads.build` and `SquadSides` (interface 21, `docs/leadership.md` LD3, LD24,
## LD29, D29), over characters standing in a world that runs nothing, in a site with no house. One
## squad per side with members, the household's then the invaders', each member joined to its
## side's; the human leading when it says so and handed its stack radio; each squad keeping claims
## the time it is told, or as long as its side's first NPC keeps a callout; the household's alone
## ambushing the doorway an attack comes through. A claim or a fight's callout is posted on the
## radio, as a member's is, and read back off the squad's ledger or the orders it posts.

const PUPPET := preload("res://scenes/character/character_base.tscn")
const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
## The doorway a posted claim names.
const DOORWAY := "door_0_0"
## A short and a long callout time (s), and the frames between them: past the short one.
const SHORT := 0.5
const LONG := 30.0
const PAST_SHORT := 45
## A house of two rooms and the one doorway between them, for the ambush rule.
const ROOMS := [
	{ "key": "hall", "type": "hall", "rect": Rect2(0, 0, 200, 200) },
	{ "key": "den", "type": "den", "rect": Rect2(200, 0, 200, 200) },
]
const OPENINGS := [{ "pos": Vector2(200, 100), "rooms": ["hall", "den"] }]

var _world: Node2D


func before_test() -> void:
	super.before_test()
	_world = auto_free(Node2D.new())
	add_child(_world)
	_world.process_mode = Node.PROCESS_MODE_DISABLED


func _npc(scene: PackedScene, callout_ttl := LONG) -> Node2D:
	var npc: Node2D = scene.instantiate()
	_world.add_child(npc)
	_brain(npc).tuning.radio.callout_ttl = callout_ttl
	return npc


func _puppet(faction: StringName) -> Node2D:
	var puppet: Node2D = PUPPET.instantiate()
	puppet.set("faction", faction)
	_world.add_child(puppet)
	return puppet


func _brain(npc: Node) -> Node:
	return npc.get_node("GoalController")


func _human(character: Node2D, leads: bool) -> SquadHuman:
	var human := SquadHuman.new()
	human.character = character
	human.leads = leads
	return human


func _build(
	members: Array,
	human: SquadHuman = null,
	claim_ttl := Squads.CLAIM_TTL_OF_NPCS,
) -> Squads.Built:
	return Squads.build(_world, members, SiteInfo.new(), human, claim_ttl)


## The squad of `faction` in `built`, failing when it has none.
func _squad(built: Squads.Built, faction: StringName) -> Node:
	assert_array(built.squads.keys()).contains([faction])
	return built.squads.get(faction)


## `speaker` radios a claim on `DOORWAY`, as a member stacking there does.
func _claim(speaker: Node2D) -> void:
	var data := StackClaim.encode(
		{ "opening": DOORWAY, "into": "hall", "slot": 1, "entry_step": "claim" },
	)
	data.merge({
		"speaker": speaker,
		"faction": speaker.get("faction"),
		"position": speaker.global_position,
	})
	EventBus.post(&"callout", data)


## `speaker` radios that it fights a hostile at `target`, as a member does on a combat decision.
func _fight(speaker: Node2D, target: Vector2) -> void:
	EventBus.post(&"callout", {
		"speaker": speaker,
		"faction": speaker.get("faction"),
		"position": speaker.global_position,
		"path": "combat/engage",
		"target_pos": target,
	})


## The doorways `squad` hears a stack forming at.
func _stacking(squad: Node) -> Array:
	return squad.stacks.ledger.openings_stacking().map(
		func(at: Dictionary) -> String: return at["opening"],
	)


func _pass_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func test_a_squad_per_side_the_household_then_the_invaders() -> void:
	var first := _npc(NpcScenes.INVADER)
	var bystander := _puppet(&"civilian")
	var guard := _npc(NpcScenes.DEFENDER)
	var second := _npc(NpcScenes.INVADER)
	var built := _build([first, bystander, guard, second])
	assert_array(built.squads.keys()).is_equal([&"household", &"invader"])
	var home := _squad(built, &"household")
	var raid := _squad(built, &"invader")
	if home == null or raid == null:
		return
	assert_str(home.name).is_equal("Squad_household")
	assert_str(raid.name).is_equal("Squad_invader")
	assert_object(home.get_parent()).is_same(_world)
	assert_object(raid.get_parent()).is_same(_world)
	assert_int(home.get_index()).is_less(raid.get_index())
	assert_array(home.members()).is_equal([guard])
	assert_array(raid.members()).is_equal([first, second])
	assert_object(_brain(guard).squad).is_same(home)
	assert_object(_brain(first).squad).is_same(raid)
	assert_object(_brain(second).squad).is_same(raid)
	assert_object(built.player_stack).is_null()


func test_a_side_with_no_members_has_no_squad() -> void:
	var built := _build([_npc(NpcScenes.INVADER)])
	assert_array(built.squads.keys()).is_equal([&"invader"])
	assert_bool(_world.has_node("Squad_household")).is_false()


func test_a_human_leads_only_when_it_says_so() -> void:
	var trooper := _npc(NpcScenes.INVADER)
	var me := _puppet(&"invader")
	var led := _squad(_build([trooper, me], _human(me, true)), &"invader")
	if led == null:
		return
	assert_object(led.leader()).is_same(me)

	var guard := _npc(NpcScenes.DEFENDER)
	var mate := _puppet(&"household")
	var followed := _squad(_build([guard, mate], _human(mate, false)), &"household")
	if followed == null:
		return
	assert_object(followed.leader()).is_same(guard)


func test_an_invading_human_gets_a_stack_radio_whose_own_claims_rally() -> void:
	var me := _puppet(&"invader")
	var built := _build([_npc(NpcScenes.INVADER), me], _human(me, false))
	var stack := built.player_stack
	assert_object(stack).is_not_null()
	if stack == null:
		return
	assert_object(stack.get_parent()).is_same(me)
	assert_object(stack.squad).is_same(_squad(built, &"invader"))
	assert_bool(stack.own_claims).is_true()


func test_a_defending_human_gets_a_stack_radio_whose_own_claims_rally_nobody() -> void:
	var me := _puppet(&"household")
	var built := _build([_npc(NpcScenes.DEFENDER), me], _human(me, true))
	var stack := built.player_stack
	assert_object(stack).is_not_null()
	if stack == null:
		return
	assert_object(stack.squad).is_same(_squad(built, &"household"))
	assert_bool(stack.own_claims).is_false()


func test_each_side_keeps_claims_as_long_as_its_first_npc_keeps_a_callout() -> void:
	var guard := _npc(NpcScenes.DEFENDER, SHORT)
	var other_guard := _npc(NpcScenes.DEFENDER, LONG)
	var trooper := _npc(NpcScenes.INVADER, LONG)
	var other_trooper := _npc(NpcScenes.INVADER, SHORT)
	var built := _build([guard, other_guard, trooper, other_trooper])
	var home := _squad(built, &"household")
	var raid := _squad(built, &"invader")
	if home == null or raid == null:
		return
	_claim(other_guard)
	_claim(other_trooper)
	assert_array(_stacking(home)).is_equal([DOORWAY])
	assert_array(_stacking(raid)).is_equal([DOORWAY])
	await _pass_frames(PAST_SHORT)
	assert_array(_stacking(home)).is_empty()
	assert_array(_stacking(raid)).is_equal([DOORWAY])


func test_a_claim_time_given_stands_for_the_npcs_own() -> void:
	var shorter := _build(
		[_npc(NpcScenes.INVADER, LONG), _npc(NpcScenes.INVADER, LONG)], null, SHORT,
	)
	var longer := _build(
		[_npc(NpcScenes.DEFENDER, SHORT), _npc(NpcScenes.DEFENDER, SHORT)], null, LONG,
	)
	var raid := _squad(shorter, &"invader")
	var home := _squad(longer, &"household")
	if raid == null or home == null:
		return
	_claim(raid.members()[1])
	_claim(home.members()[1])
	await _pass_frames(PAST_SHORT)
	assert_array(_stacking(raid)).is_empty()
	assert_array(_stacking(home)).is_equal([DOORWAY])


func test_a_squad_of_no_npc_keeps_no_claim() -> void:
	var mate := _puppet(&"invader")
	var raid := _squad(_build([_puppet(&"invader"), mate]), &"invader")
	if raid == null:
		return
	_claim(mate)
	await _pass_frames(2)
	assert_array(_stacking(raid)).is_empty()


func test_only_the_household_s_squad_ambushes_the_doorway_an_attack_comes_through() -> void:
	var site := SiteInfo.new()
	site.doorways = Doorways.new(null, OPENINGS, ROOMS)
	var guard := _npc(NpcScenes.DEFENDER)
	var trooper := _npc(NpcScenes.INVADER)
	guard.position = Vector2(100, 60)
	trooper.position = Vector2(100, 140)
	Squads.build(_world, [guard, trooper], site, null)
	var orders: Array = []
	var listen := func(topic: StringName, data: Dictionary) -> void:
		if topic == &"order":
			orders.append([data["faction"], data["kind"], data["opening"]])
	EventBus.posted.connect(listen)
	_fight(guard, Vector2(300, 100))
	_fight(trooper, Vector2(300, 100))
	EventBus.posted.disconnect(listen)
	assert_array(orders).is_equal([[&"household", "ambush", "door_200_100"]])


func test_the_side_table() -> void:
	assert_bool(SquadSides.ambushes_attacks(&"household")).is_true()
	assert_bool(SquadSides.own_claims_rally(&"household")).is_false()
	assert_bool(SquadSides.heads_for_entrance(&"household")).is_false()
	assert_bool(SquadSides.ambushes_attacks(&"invader")).is_false()
	assert_bool(SquadSides.own_claims_rally(&"invader")).is_true()
	assert_bool(SquadSides.heads_for_entrance(&"invader")).is_true()
	for other: StringName in [&"civilian", &"player"]:
		assert_bool(SquadSides.ambushes_attacks(other)).is_false()
		assert_bool(SquadSides.own_claims_rally(other)).is_false()
		assert_bool(SquadSides.heads_for_entrance(other)).is_true()
	assert_bool(SquadSides.heads_for_entrance(null)).is_true()
