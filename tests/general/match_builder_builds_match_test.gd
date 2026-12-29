extends GameTest
## The match-assembly module (`MatchBuilder.populate`, declared with `s.declared_match`, read with
## `t.world.match_handle`): a match populated on a generated house is the match Main plays. The
## handle's world, rooms and openings are those of the house; each side has its count; the invaders
## carry Main's default kit (1 stun, 1 frag, a steel III plate front and back: `docs/outfits.md`
## O11) and are one police unit (`zenitex` or `trauma`, O15) ranked lead (2), sergeant (1), the rest
## troopers (0) in spawn order; one squad per faction, led by the rank rule (`docs/leadership.md`
## LD3: the highest rank, the first spawned among equals); and every NPC's controller has the
## house's rooms and openings and its side's squad, an invader the front entrance as its
## `entry_point`.
##
## The controllers are read at the start of `run`, before their first tick (a controller hands its
## `entry_point` to its perception on it). Von is down: the NPCs hold steady.

const SEED := 18
const ENTRANCE := Vector2(440, 350)
const DEFENDERS := 2
const INVADERS := 3
## The police units' styles (`docs/outfits.md` O15).
const POLICE_UNITS := [&"zenitex", &"trauma"]
## The plate Main's invaders wear front and back (O11).
const PLATE := &"steel_iii"


func describe() -> Dictionary:
	return {
		"name": "MatchBuilder builds the match Main plays",
		"description": "A match declared with s.declared_match on a generated house: the handle "
			+ "names the house's world, rooms and openings; each side has its count; the invaders "
			+ "carry a stun, a frag and plates and are one police unit ranked lead and sergeant; "
			+ "one squad per side led by the rank rule; every NPC bound to the house and its "
			+ "squad.",
		"tags": ["setup", "match", "spawn", "squad", "leadership"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.house(SEED, "", ENTRANCE)
	s.von_down()
	s.declared_match({ "defenders": { "count": DEFENDERS }, "invaders": { "count": INVADERS } })


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	if not t.require(handle != null, "t.world.match_handle returns the match's handle"):
		return
	var brains := {}
	for c in handle.combatants:
		brains[c] = TestContext.controller_of(c)
	var house := handle.house
	if not t.require(
			handle.world == t.world and house != null and house.get_parent() == t.world,
			"premise: the handle names the test world and a house standing in it",
	):
		return
	var rooms := WorldGen.get_rooms(house)
	var openings := WorldGen.get_openings(house)
	if not t.require(not rooms.is_empty(), "premise: the house has rooms"):
		return
	t.check(handle.rooms == rooms, "the handle's rooms are the house's")
	t.check(handle.doorways.openings() == openings, "the handle's openings are the house's")
	var front := _front(openings)
	if not t.require(front != Vector2.ZERO, "premise: the house has a front entrance"):
		return

	var combatants: Array = handle.combatants
	var defenders := _side(combatants, Factions.HOUSEHOLD)
	var invaders := _side(combatants, Factions.INVADER)
	t.expect_eq(defenders.size(), DEFENDERS, "the defenders number their count")
	t.expect_eq(invaders.size(), INVADERS, "the invaders number their count")
	t.expect_eq(combatants.size(), DEFENDERS + INVADERS, "nobody else is in the match")
	_check_kit(t, defenders, invaders)
	_check_squads(t, handle.squads, defenders, invaders)
	_check_bound(t, handle, brains, front)


## The position of the front entrance among `openings`, `Vector2.ZERO` with none.
func _front(openings: Array) -> Vector2:
	var front := Vector2.ZERO
	for o: Dictionary in openings:
		if o.get("front", false):
			front = o["pos"]
	return front


## The `combatants` of `faction`, in spawn order.
func _side(combatants: Array, faction: StringName) -> Array:
	return combatants.filter(func(c): return c.get("faction") == faction)


## The invaders carry Main's default kit and are one police unit ranked in spawn order; the
## defenders carry no grenades.
func _check_kit(t: TestContext, defenders: Array, invaders: Array) -> void:
	for c in invaders:
		t.expect_eq(
			c.inventory.item_count(ItemRegistry.STUN_SLOT),
			1,
			"%s carries one stun" % c.name,
		)
		t.expect_eq(
			c.inventory.item_count(ItemRegistry.FRAG_SLOT),
			1,
			"%s carries one frag" % c.name,
		)
		var kit: Dictionary = c.wardrobe.outfit.view()
		t.check(
			kit["front_plate"]["type"] == PLATE and kit["back_plate"]["type"] == PLATE,
			"%s wears a steel III plate front and back (%s, %s)"
				% [c.name, kit["front_plate"]["type"], kit["back_plate"]["type"]],
		)
	for c in defenders:
		t.check(
			c.inventory.item_count(ItemRegistry.STUN_SLOT) == 0
				and c.inventory.item_count(ItemRegistry.FRAG_SLOT) == 0,
			"defender %s carries no grenades" % c.name,
		)
	var unit: StringName = invaders[0].wardrobe.style if not invaders.is_empty() else &""
	t.check(POLICE_UNITS.has(unit), "the invaders are a police unit (%s)" % unit)
	t.check(
		invaders.all(func(c): return c.wardrobe.style == unit),
		"every invader wears the one unit's style (%s)"
			% str(invaders.map(func(c): return c.wardrobe.style)),
	)
	t.expect_eq(
		invaders.map(func(c): return c.wardrobe.rank),
		[2, 1, 0],
		"the invaders are ranked lead, sergeant, trooper in spawn order",
	)


## One squad per faction in `squads`, each over its side's NPCs and led by the rank rule.
func _check_squads(t: TestContext, squads: Dictionary, defenders: Array, invaders: Array) -> void:
	t.expect_eq(squads.size(), 2, "one squad per faction")
	var sides := {
		Factions.HOUSEHOLD: defenders,
		Factions.INVADER: invaders,
	}
	for faction in sides:
		var squad: Node = squads.get(faction)
		if not t.check(squad != null, "the %s side has a squad" % faction):
			continue
		var members: Array = sides[faction]
		t.check(squad.members() == members, "the %s squad is that side's NPCs" % faction)
		t.check(
			squad.leader() == members[0],
			"the %s squad is led by %s by the rank rule (led by %s)"
				% [faction, members[0].name, squad.leader().name if squad.leader() else "nobody"],
		)


## Every combatant of `handle`'s controller (in `brains`, read before their first tick) has the
## house's rooms and openings and its side's squad, an invader the `front` entrance as its
## `entry_point`.
func _check_bound(t: TestContext, handle: MatchHandle, brains: Dictionary, front: Vector2) -> void:
	var combatants: Array = handle.combatants
	var openings: Array = t.world.get("openings")
	var squads: Dictionary = handle.squads
	for c in combatants:
		var brain: Node = brains[c]
		if not t.check(brain != null, "%s has a controller" % c.name):
			continue
		t.check(brain.rooms == t.rooms, "%s's controller has the house's rooms" % c.name)
		t.check(
			brain.doorways == handle.doorways and brain.doorways.openings() == openings,
			"%s's controller has the house's doorways" % c.name,
		)
		t.check(
			brain.squad == squads.get(c.get("faction")),
			"%s's controller has its side's squad" % c.name,
		)
	for c in _side(combatants, Factions.INVADER):
		t.check(
			brains[c] != null and brains[c].entry_point == front,
			"invader %s heads for the front entrance %s (entry_point %s)"
				% [c.name, str(front), str(brains[c].entry_point if brains[c] else null)],
		)
