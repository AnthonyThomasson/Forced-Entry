extends GameTest
## One `Doorways` per house (`doorways.gd`, interface 23): in a built match every NPC (its
## controller and its perception), both sides' squads and the human's stack radio hold the match
## handle's own, one that joins later by `MatchBuilder.enter` too, so a way in is laid once and
## everyone is answered with the same geometry instance; and nothing keeps it past the match: freed,
## its doorways and a geometry they laid are gone.
##
## The freed case is a match of its own, built in a world of its own under the test's, so it can be
## torn down mid-test. Read by name, so a missing piece fails the assertion that names it. Von is
## down: the NPCs hold steady.

const SEED := 18
const ENTRANCE := Vector2(440, 350)
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
## The human's stack radio, loaded by path and attached by name.
const STACK_SCRIPT := "res://scenes/ai/team/player_stack.gd"
## The NPC that joins the match once it is built.
const LATECOMER := preload("res://scenes/ai/npc_defender.tscn")


func describe() -> Dictionary:
	return {
		"name": "A match has one Doorways for its house",
		"description": "Every NPC, both squads and the human's stack of a built match hold the "
			+ "same doorways and get the same geometry instance for a way in; torn down with "
			+ "its match, neither is left alive.",
		"tags": ["setup", "match", "entry", "squad", "stack"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.house(SEED, "", ENTRANCE)
	s.von_down()
	s.actor(&"me", &"puppet", ENTRANCE + Vector2(0, 120))
	s.declared_match({
		"defenders": { "count": 1 }, "invaders": { "count": 2 },
		"human": { "actor": &"me", "side": &"invader" },
	})


func run(t: TestContext) -> void:
	await t.frames(4)  # A controller hands its perception the doorways on its first beat.
	var handle: MatchHandle = t.world.match_handle
	var doorways: Variant = handle.get("doorways")
	if not t.require(doorways != null, "the match holds its house's doorways"):
		return
	var perceptions := _check_npcs(t, handle, doorways)
	if not t.require(perceptions.size() == 3, "premise: the match has its three NPCs"):
		return
	_check_squads_and_human(t, handle, doorways)
	await _check_latecomer(t, handle, doorways, perceptions)
	_check_one_geometry(t, handle, perceptions)
	await _check_freed(t)


## Every NPC's controller and perception hold `doorways`; their perceptions, by NPC.
func _check_npcs(t: TestContext, handle: MatchHandle, doorways: Variant) -> Dictionary:
	var perceptions := {}
	for c: Node in handle.combatants:
		var brain := TestContext.controller_of(c)
		if brain == null or c == handle.human.node:  # The human's puppet has no NPC brain.
			continue
		_check_npc(t, c, doorways, perceptions)
	return perceptions


## NPC `c`'s controller and perception hold `doorways`; its perception is added to `perceptions`.
func _check_npc(t: TestContext, c: Node, doorways: Variant, perceptions: Dictionary) -> void:
	var brain := TestContext.controller_of(c)
	var perception: Object = brain.get("_perception")
	perceptions[c.name] = perception
	t.check(
		is_same(brain.get("doorways"), doorways),
		"%s's controller holds the match's doorways" % c.name,
	)
	t.check(
		is_same(perception.get("entry").get("doorways"), doorways),
		"%s's perception holds the match's doorways" % c.name,
	)


## An NPC that joins the built match by `MatchBuilder.enter` holds `doorways` as the others do.
func _check_latecomer(
	t: TestContext,
	handle: MatchHandle,
	doorways: Variant,
	perceptions: Dictionary,
) -> void:
	var late: Node2D = LATECOMER.instantiate()
	late.name = "Latecomer"
	MatchBuilder.enter(handle, late, (handle.rooms[0]["rect"] as Rect2).get_center())
	await t.frames(4)
	_check_npc(t, late, doorways, perceptions)


## Both squads and the human's stack radio hold `doorways`.
func _check_squads_and_human(t: TestContext, handle: MatchHandle, doorways: Variant) -> void:
	t.expect_eq(handle.squads.size(), 2, "each side has its squad")
	for faction: StringName in handle.squads:
		var stacks: Object = handle.squads[faction].get("stacks")
		t.check(
			is_same(stacks.get("doorways"), doorways),
			"the %s squad holds the match's doorways" % faction,
		)
	if t.require(handle.player_stack != null, "premise: the human has its stack radio"):
		t.check(
			is_same(handle.player_stack.get("_doorways"), doorways),
			"the human's stack holds the match's doorways",
		)


## Asked through each holder, one way in is one geometry instance.
func _check_one_geometry(t: TestContext, handle: MatchHandle, perceptions: Dictionary) -> void:
	var way := _a_way_in(handle)
	var asked := {}
	for npc: StringName in perceptions:
		asked[npc] = perceptions[npc].get("entry").geometry(way[0], way[1])
	for faction: StringName in handle.squads:
		var stacks: Object = handle.squads[faction].get("stacks")
		asked["%s squad" % faction] = stacks.get("doorways").geometry(way[0], way[1])
	if handle.player_stack != null:
		var held: Object = handle.player_stack.get("_doorways")
		asked["the human"] = held.geometry(way[0], way[1])
	var first: Variant = asked.values()[0]
	if not t.require(first != null, "premise: %s>%s is a way in" % way):
		return
	for who: Variant in asked:
		t.check(
			is_same(asked[who], first),
			"%s gets the one geometry of %s>%s" % [who, way[0], way[1]],
		)


## The first way in of the match's house: `[opening id, room key]`.
func _a_way_in(handle: MatchHandle) -> Array:
	var opening: Dictionary = WorldGen.get_openings(handle.house)[0]
	return [String(HouseRooms.opening_id(opening)), String(opening["rooms"][0])]


## A match of its own, torn down: nothing of its doorways is left.
func _check_freed(t: TestContext) -> void:
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.world.add_child(viewport)
	var held := await _held_by_a_match(viewport)
	if not t.require(not held.is_empty(), "premise: the second match laid a way in"):
		return
	t.check(
		held["doorways"].get_ref() != null and held["geometry"].get_ref() != null,
		"premise: while the match stands, its doorways and their geometry live",
	)
	viewport.queue_free()
	await t.frames(3)
	for key: String in held:
		t.check(held[key].get_ref() == null, "the match freed, its %s is gone" % key)


## Build a match under `viewport`, its NPCs, squads and a stack radio holding its doorways and a
## way in laid: `WeakRef`s to the doorways and that geometry (`{}` when none was built). Nothing
## else of it is held once this returns.
func _held_by_a_match(viewport: SubViewport) -> Dictionary:
	var root := Node2D.new()
	root.name = "World"
	viewport.add_child(root)
	var handle := await MatchBuilder.build({
		"seed": SEED, "entrance": ENTRANCE,
		"defenders": { "count": 1 }, "invaders": { "count": 1 },
	}, root)
	if handle == null:
		return {}
	var doorways: Variant = handle.get("doorways")
	var stack: GDScript = load(STACK_SCRIPT)
	stack.call("attach", handle.combatants[0], doorways)
	await viewport.get_tree().physics_frame
	await viewport.get_tree().physics_frame
	var way := _a_way_in(handle)
	var geometry: Variant = doorways.geometry(way[0], way[1])
	if geometry == null:
		return {}
	return { "doorways": weakref(doorways), "geometry": weakref(geometry) }
