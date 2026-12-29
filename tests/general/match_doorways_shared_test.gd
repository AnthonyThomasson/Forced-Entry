extends GameTest
## One `Doorways` per house (`doorways.gd`, interface 23): in a built match every NPC (its
## controller and its perception), both sides' squads and the human's stack radio hold the match
## handle's own, one that joins later by `MatchBuilder.enter` too, so a way in is laid once and
## everyone is answered with the same geometry instance; and nothing keeps it past the match: freed,
## its doorways and a geometry they laid are gone.
##
## What is laid or ranked of the house is worked out by the first NPC that asks and is the next
## one's too: a doorway's view, a doorway's ambush posts (never answered to an ask that looks
## through no bodies) and the set of bodies a walk is carved round.
##
## The freed case is a match of its own, built in a world of its own under the test's, so it can be
## torn down mid-test. Read by name, so a missing piece fails the assertion that names it. Von is
## down: the NPCs hold steady.

const SEED := 18
const ENTRANCE := Vector2(440, 350)
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const CountingVision := preload("res://tests/_ai/counting_vision.gd")
## How far (px) off the point asked for the body in the way of `slot_reach` stands.
const BODY_OFF := 40.0
## The human's stack radio, loaded by path and attached by name.
const STACK_SCRIPT := "res://scenes/ai/team/player_stack.gd"
## The NPC that joins the match once it is built.
const LATECOMER := preload("res://scenes/ai/npc_defender.tscn")


func describe() -> Dictionary:
	return {
		"name": "A match has one Doorways for its house",
		"description": "Every NPC, both squads and the human's stack of a built match hold the "
			+ "same doorways and get the same geometry instance for a way in; its view, its "
			+ "ambush posts and a set of bodies are worked out once; torn down with its match, "
			+ "none of it is left alive.",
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
	var two := perceptions.values().slice(0, 2)
	_check_one_view(t, handle, two)
	_check_one_ranking(t, handle, two)
	_check_one_body_set(t, handle, two)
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


## Both NPCs' walks read the match's doorways, where a doorway's view is laid by the first ask.
## The view's depth is changed first, so whatever the NPCs have already asked for is laid afresh.
func _check_one_view(t: TestContext, handle: MatchHandle, two: Array) -> void:
	var walks: Array = two.map(func(p): return p.get("views").get("views"))
	for walk: Object in walks:
		if not t.require(
				is_same(walk.get("doorways"), handle.doorways),
				"each NPC's walk reads the match's doorways",
		):
			return
	var way := _a_way_in(handle)
	StaticLedger.override(
		DoorwayConfig, &"door_view_depth", DoorwayConfig.door_view_depth + 1.0,
	)
	var sight := _count_rays(handle)
	var first: Variant = walks[0].get("doorways").door_view(way[0], way[1])
	var cast := sight.rays
	var second: Variant = walks[1].get("doorways").door_view(way[0], way[1])
	t.check(cast > 0 and not first.is_empty(), "premise: the first ask lays the view")
	t.check(second == first, "the second NPC gets the same view")
	t.expect_eq(sight.rays, cast, "which is not laid again")


## Sight that counts the rays the match's doorways cast, from here on.
func _count_rays(handle: MatchHandle) -> LaySight:
	var sight := LaySight.new()
	handle.doorways.vision = sight
	return sight


## One ambush ranking of a doorway serves both NPCs, and never an ask that looks through no bodies.
func _check_one_ranking(t: TestContext, handle: MatchHandle, two: Array) -> void:
	var way := _a_way_in(handle)
	var doorways := handle.doorways
	var g := doorways.geometry(way[0], way[1])
	var sight := _count_rays(handle)
	var work: Dictionary = doorways.posts.ambush_start(doorways, g, two[0].get("_character"))
	if not t.require(not work.has("ranking"), "premise: the doorway is not ranked yet"):
		return
	doorways.posts.ambush_step(work, doorways.posts.AMBUSH_WHOLE)
	var cast := sight.rays
	var again: Dictionary = doorways.posts.ambush_start(doorways, g, two[1].get("_character"))
	t.check(cast > 0, "premise: ranking the doorway casts rays")
	t.check(
		again.has("ranking") and is_same(again["ranking"], work["ranking"]),
		"the second NPC gets the one ranking of the doorway",
	)
	t.expect_eq(sight.rays, cast, "which is not ranked again")
	t.check(
		not doorways.posts.ambush_start(doorways, g).has("ranking"),
		"an ask that looks through no bodies is not answered with it",
	)


## Both NPCs ask whether a body in the way seals a point: one set of bodies, one avoid map.
func _check_one_body_set(t: TestContext, handle: MatchHandle, two: Array) -> void:
	var map := NavWorld.map_of(handle.world)
	if not t.require(NavBuilder.ready(map), "premise: the match's map is up"):
		return
	var to := NavBuilder.snap(map, (handle.rooms[0]["rect"] as Rect2).get_center())
	var body := to + Vector2(BODY_OFF, 0.0)
	var starts := NavBuilder.avoid_starts
	var verdicts: Array = two.map(func(p): return p.get("entry").slot_reach(to, [body]))
	if not t.require(verdicts == [-1, -1], "premise: the carved map is baking (%s)" % [verdicts]):
		return
	var sets: Variant = handle.doorways.get("body_maps")
	t.check(
		sets != null and sets.kept().size() == 1,
		"the match's doorways keep the one set of bodies both asked about",
	)
	t.expect_eq(NavBuilder.avoid_starts, starts + 1, "and one avoid map is baked for it")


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


## Build a match under `viewport`, its NPCs, squads and a stack radio holding its doorways, a way
## in laid, its view, its ambush posts ranked and a set of bodies kept: `WeakRef`s to the doorways,
## that geometry and the parts that keep the rest (`{}` when none was built). Nothing else of it is
## held once this returns.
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
	if geometry == null or doorways.door_view(way[0], way[1]).is_empty():
		return {}
	doorways.posts.ambush_spot(doorways, geometry, Vector2i(0, 1), handle.combatants[0])
	var at := (handle.rooms[0]["rect"] as Rect2).get_center()
	doorways.slot_reach(handle.combatants[0].position, at, [at + Vector2(BODY_OFF, 0.0)])
	return {
		"doorways": weakref(doorways), "geometry": weakref(geometry),
		"posts": weakref(doorways.posts), "body sets": weakref(doorways.body_maps),
	}


## Sight that counts the rays a view and a ranking are worked out with too.
class LaySight:
	extends CountingVision

	func wall_hit(space: PhysicsDirectSpaceState3D, from: Vector2, to: Vector2) -> Dictionary:
		rays += 1
		return super.wall_hit(space, from, to)

	func sight_hit(
		space: PhysicsDirectSpaceState3D, from: Vector2, to: Vector2, exclude: Array,
	) -> Dictionary:
		rays += 1
		return super.sight_hit(space, from, to, exclude)
