extends GameTest
## #345: one civilian joins a match in progress (docs/civilians.md CV17): dressed in a look of the
## starting crowd, empty-handed, listed, no combatant, and walking; with no point named on a clear
## sidewalk spot, with one exactly there. It works in a lone house and in a match that started with
## no civilians, where the first joiner's look serves the later ones; with no ground outside there
## is no spot and nothing is added.

const District := preload("res://tests/_worldgen/district_probe.gd")
const MainProbe := preload("res://tests/_main/main_probe.gd")
const ArenaBuilder := preload("res://scenes/testing/arena_builder.gd")
const SEED := 7
const PLAN := "garage_home"
## Civilians of the district match before anyone joins.
const STARTING := 6
## Twice the match's spawn clearance (20 px), less float rounding.
const APART := 39.9
## A civilian that has moved this far (px) from where it started walks.
const WALKED := 40.0
## The crew looks the civilians borrow.
const LOOKS := [&"merc", &"borg"]


func describe() -> Dictionary:
	return {
		"name": "A civilian joins a match in progress",
		"description": "Joined mid-match it is dressed, empty-handed, listed and walks; on a clear "
			+ "sidewalk spot, or exactly at a named point; in a lone house and a match with none.",
		"tags": ["setup", "match", "district", "civilian", "spawn"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, PLAN)
	s.von_down()
	s.declared_match({ "civilians": STARTING })


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	var starting: Array = handle.crowd.civilians.duplicate()
	if not t.require(starting.size() == STARTING, "premise: %d civilians" % STARTING):
		return
	await t.seconds(2.0)
	var joiner: Node2D = handle.crowd.join()
	if not t.require(joiner != null, "one joins"):
		return
	_check_joiner(t, handle, joiner, starting)
	_check_spot(t, handle, joiner)
	var from := joiner.global_position
	var walked := func() -> bool: return joiner.global_position.distance_to(from) > WALKED
	t.check(await t.until(walked, 20.0), "it walks")

	var taken: Vector2 = (starting[0] as Node2D).global_position
	var exact: Node2D = handle.crowd.join(taken)
	if not t.require(exact != null, "one joins at a named point"):
		return
	t.check(
		exact.global_position.distance_to(taken) < 0.1,
		"it stands exactly there, another standing there or not (%s)" % exact.global_position,
	)
	t.expect_eq(exact.name, &"Civilian 8", "numbered after the one before")
	handle.crowd.leave(exact)
	# Its node gone, its name is free: a number used again would show.
	await t.frames(2)
	var next: Node2D = handle.crowd.join()
	if not t.require(next != null, "one joins after it left"):
		return
	t.expect_eq(next.name, &"Civilian 9", "a number is never used twice")
	await _check_lone_house(t)
	await _check_no_ground(t)


## `joiner` is the crowd's newest, dressed in a look of one of `starting`, holding nothing.
func _check_joiner(
	t: TestContext,
	handle: MatchHandle,
	joiner: Node2D,
	starting: Array,
) -> void:
	t.expect_eq(handle.crowd.civilians.size(), starting.size() + 1, "it is listed")
	t.check(handle.crowd.civilians.back() == joiner, "last, in spawn order")
	t.expect_eq(joiner.name, &"Civilian 7", "numbered after the starting crowd")
	t.check(not handle.combatants.has(joiner), "no combatant")
	t.expect_eq(joiner.get("faction"), &"civilian", "a civilian")
	var worn := _look(joiner)
	t.check(
		starting.any(func(c: Node) -> bool: return _look(c) == worn),
		"it wears the look of one of the starting crowd (%s)" % [worn],
	)
	t.check(joiner.wardrobe.outfit.worn("body") != &"", "dressed")
	for slot in ["head", "vest", "front_plate", "back_plate"]:
		t.expect_eq(joiner.wardrobe.outfit.worn(slot), &"", "no %s" % slot)
	var inventory: CharacterInventory = joiner.inventory
	t.check(
		(
			inventory.current_slot() == ItemRegistry.UNARMED_SLOT
			and inventory.gun_slot() < 0
			and not inventory.has_item(ItemRegistry.FISTS_SLOT)
			and not inventory.has_item(ItemRegistry.KEY_SLOT)
			and not inventory.has_item(ItemRegistry.FRAG_SLOT)
			and not inventory.has_item(ItemRegistry.STUN_SLOT)
		),
		"it carries only its bare hands",
	)


## `joiner` stands on a sidewalk, clear of every civilian and combatant.
func _check_spot(t: TestContext, handle: MatchHandle, joiner: Node2D) -> void:
	var at := joiner.global_position
	var streets := DistrictReads.get_district_street(handle.district)
	t.check(District.covered(streets, at, "sidewalk"), "on a sidewalk (%s)" % at)
	for other: Node2D in handle.crowd.civilians + handle.combatants:
		if other != joiner:
			t.check(at.distance_to(other.global_position) >= APART, "clear of %s" % other.name)


## A lone house match with no civilians takes joiners on its sidewalk: they share one look, stand
## for want of walkways, and are the same for the same match.
func _check_lone_house(t: TestContext) -> void:
	var first := await _lone_house(t)
	var second := await _lone_house(t)
	var one: Node2D = first.crowd.join()
	var two: Node2D = first.crowd.join()
	var again: Node2D = second.crowd.join()
	if not t.require(one != null and two != null and again != null, "three join the lone houses"):
		return
	t.expect_eq(one.name, &"Civilian", "the first civilian of the match")
	t.expect_eq(two.name, &"Civilian 2", "the second")
	t.check(LOOKS.has(one.wardrobe.style), "a crew look (%s)" % one.wardrobe.style)
	t.expect_eq(_look(two), _look(one), "the look drawn for the first serves the next")
	var streets := WorldGen.get_street(first.house)
	t.check(District.covered(streets, one.global_position, "sidewalk"), "on the sidewalk")
	t.check(one.global_position.distance_to(two.global_position) >= APART, "clear of each other")
	t.expect_eq(_look(again), _look(one), "the same match, the same look")
	t.expect_eq(again.position, one.position, "and the same spot")
	var from := one.global_position
	await t.seconds(2.0)
	t.check(
		one.global_position.distance_to(from) < 1.0,
		"with no walkways it stands (%.1f px)" % one.global_position.distance_to(from),
	)
	_check_freed(t, second)


## Characters of `handle` freed by another hand, a civilian and a combatant, are no bar to a join.
## The world goes at once: nothing else in it is asked to mind them.
func _check_freed(t: TestContext, handle: MatchHandle) -> void:
	(handle.crowd.civilians[0] as Node).free()
	(handle.combatants[0] as Node).free()
	t.check(handle.crowd.join() != null, "one joins with freed characters about")
	handle.world.free()


## A match in an arena, with no ground outside: no spot, nothing added; a named point serves.
func _check_no_ground(t: TestContext) -> void:
	var yard := MainProbe.viewport(t)
	var arena := ArenaBuilder.build({ "rect": Rect2(0, 0, 600, 400) }, yard)
	var handle := await _built(yard, arena)
	var nodes := handle.world.get_child_count()
	t.check(handle.crowd.join() == null, "no spot, no civilian")
	t.expect_eq(handle.crowd.civilians.size(), 0, "none listed")
	t.expect_eq(handle.world.get_child_count(), nodes, "nothing added")
	var named: Node2D = handle.crowd.join(Vector2(300, 200))
	if not t.require(named != null, "one joins at a named point"):
		return
	t.check(named.global_position.distance_to(Vector2(300, 200)) < 0.1, "there")


## A lone house match with no civilians, in a world of its own.
func _lone_house(t: TestContext) -> MatchHandle:
	var yard := MainProbe.viewport(t)
	return await _built(yard, WorldGen.generate(SEED, PLAN, Vector2(600, 800), yard))


## The handle of a match in `house`, in a world of its own under `yard`.
func _built(yard: SubViewport, house: Node2D) -> MatchHandle:
	var world := Node2D.new()
	yard.add_child(world)
	return await MatchBuilder.build(MatchBuilder.spec({ "seed": SEED, "house": house }), world)


## The look `civilian` wears.
func _look(civilian: Node) -> Array:
	return [civilian.wardrobe.style, civilian.wardrobe.look_seed]
