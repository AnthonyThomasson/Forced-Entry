extends GameTest
## #270: where a match's civilians start and what they are. A declared count of them (far more than
## a match's 20, so that a rule not kept shows) stands on the district's sidewalks, off every
## tower's body, out of the straight strip of the house's front door, and clear of every combatant
## and of each other. Each is on no side: no squad has it; it carries nothing but its bare hands,
## wears no armour, and is drawn in one of the crew looks with a seed of its own.

const District := preload("res://tests/_worldgen/district_probe.gd")
const SEED := 7
const PLAN := "garage_home"
const COUNT := 200
## Twice the match's spawn clearance (20 px), less float rounding.
const APART := 39.9
## A tower's body: its wall (6 px) and the podium band (20 px) round its rooms.
const TOWER_BODY := 26.0
## The crew looks the civilians borrow.
const LOOKS := [&"merc", &"borg"]


func describe() -> Dictionary:
	return {
		"name": "Civilians start on the sidewalks, clear of everyone, empty-handed",
		"description": "A district match with a declared count of civilians: on sidewalk ground, "
			+ "off the towers and the front-door strip, apart from combatants and each other; "
			+ "unarmed, unarmoured, in crew looks of their own, on no side.",
		"tags": ["setup", "match", "district", "civilian", "spawn"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, PLAN)
	s.von_down()
	s.declared_match({
		"civilians": COUNT,
		"defenders": { "count": 5 },
		"invaders": { "count": 5 },
	})


func run(t: TestContext) -> void:
	var handle: Dictionary = t.world.match_handle
	var civilians: Array = handle["civilians"]
	if not t.require(civilians.size() == COUNT, "%d civilians stand" % civilians.size()):
		return
	_check_ground(t, handle, civilians)
	_check_apart(t, handle, civilians)
	var seeds := {}
	for civilian: Node2D in civilians:
		_check_kit(t, civilian)
		seeds[civilian.wardrobe.look_seed] = true
		t.check(LOOKS.has(civilian.wardrobe.style), "%s is drawn in a crew look" % civilian.name)
	t.expect_eq(seeds.size(), COUNT, "each has a look seed of its own")
	for squad: Node in (handle["squads"] as Dictionary).values():
		for member: Node in squad.members():
			t.check(not civilians.has(member), "%s is in no squad" % member.name)


## Every civilian on a sidewalk, off the towers and out of the front door's strip.
func _check_ground(t: TestContext, handle: Dictionary, civilians: Array) -> void:
	var district: Node2D = handle["district"]
	var streets := DistrictReads.get_district_street(district)
	var towers := DistrictReads.get_towers(district)
	var fronts: Array = handle["openings"].filter(func(o: Dictionary) -> bool: return o["front"])
	var front: Dictionary = fronts[0]
	var along := (front["outward"][0] as Vector2).orthogonal()
	var off_walk: Array = []
	var in_tower: Array = []
	var in_strip: Array = []
	for civilian: Node2D in civilians:
		var at := civilian.global_position
		if not District.covered(streets, at, "sidewalk"):
			off_walk.append(civilian.name)
		for tower: Dictionary in towers:
			if (tower["rect"] as Rect2).grow(TOWER_BODY).has_point(at):
				in_tower.append(civilian.name)
		if absf((at - front["pos"]).dot(along)) <= float(front["width"]) / 2.0:
			in_strip.append(civilian.name)
	t.check(off_walk.is_empty(), "all start on a sidewalk (off it: %s)" % str(off_walk))
	t.check(in_tower.is_empty(), "none in a tower's body (%s)" % str(in_tower))
	t.check(in_strip.is_empty(), "none in the front door's strip (%s)" % str(in_strip))


## Every civilian clear of every combatant and every other civilian.
func _check_apart(t: TestContext, handle: Dictionary, civilians: Array) -> void:
	var others: Array = handle["combatants"] + civilians
	var crowded: Array = []
	for civilian: Node2D in civilians:
		for other: Node2D in others:
			if other != civilian and civilian.global_position.distance_to(
					other.global_position
			) < APART:
				crowded.append("%s by %s" % [civilian.name, other.name])
	t.check(crowded.is_empty(), "all start clear of everyone (%s)" % str(crowded.slice(0, 5)))


## `civilian` carries only its bare hands and wears no armour.
func _check_kit(t: TestContext, civilian: Node) -> void:
	var inventory: CharacterInventory = civilian.inventory
	t.check(
		(
			inventory.current_slot() == ItemRegistry.UNARMED_SLOT
			and inventory.gun_slot() < 0
			and not inventory.has_item(ItemRegistry.FISTS_SLOT)
			and not inventory.has_item(ItemRegistry.KEY_SLOT)
			and not inventory.has_item(ItemRegistry.FRAG_SLOT)
			and not inventory.has_item(ItemRegistry.STUN_SLOT)
		),
		"%s carries only its bare hands" % civilian.name,
	)
	for slot in ["head", "vest", "front_plate", "back_plate"]:
		t.expect_eq(civilian.wardrobe.outfit.worn(slot), &"", "%s: no %s" % [civilian.name, slot])
