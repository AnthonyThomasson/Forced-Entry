extends GameTest
## #270: how many civilians a match gets. The match spec names no count by default, as Main's does:
## a district match then has 100, a match in a lone house none, and a test world's declared match
## none unless it names a count. Civilians are the handle's `civilians`, never its `combatants`,
## and no controller of theirs is a combat one (the group `npc_controllers`), so the match HUD, the
## verdict and the command server never count them.

const MainProbe := preload("res://tests/_main/main_probe.gd")
## The spec's number (docs/civilians.md CV13), not the code's.
const IN_A_DISTRICT := 100
const SEED := 7
const PLAN := "garage_home"


func describe() -> Dictionary:
	return {
		"name": "A district match has 100 civilians, a lone house and a test world none",
		"description": "Matches built from the default spec: 100 civilians in a district, none in "
			+ "a lone house; a test world's declared district match has none unless it names a "
			+ "count; civilians are no combatants.",
		"tags": ["setup", "match", "district", "civilian", "spawn"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, PLAN)
	s.von_down()
	s.declared_match({})


func run(t: TestContext) -> void:
	var declared: Dictionary = t.world.match_handle
	t.expect_eq(
		(declared["civilians"] as Array).size(), 0, "a test world that names no count has none"
	)
	var district := await _built(t, { "seed": SEED, "plan": PLAN })
	if not t.require(district.has("district"), "premise: the default spec builds a district"):
		return
	var civilians: Array = district["civilians"]
	t.expect_eq(civilians.size(), IN_A_DISTRICT, "a district match from the default spec has 100")
	_check_apart(t, district, civilians)
	var yard := MainProbe.viewport(t)
	var house := WorldGen.generate(SEED, PLAN, Vector2(600, 800), yard)
	var lone := await _built(t, { "seed": SEED, "house": house })
	if not t.require(not lone.is_empty() and not lone.has("district"), "premise: a lone house"):
		return
	t.expect_eq((lone["civilians"] as Array).size(), 0, "a lone house has none")


## The handle of a match built from `overrides` over the default spec, as Main builds one, in a
## world of its own.
func _built(t: TestContext, overrides: Dictionary) -> Dictionary:
	var house: Node2D = overrides.get("house")
	var parent: Node = house.get_parent() if house != null else MainProbe.viewport(t)
	var world := Node2D.new()
	parent.add_child(world)
	return await MatchBuilder.build(MatchBuilder.spec(overrides), world)


## No civilian is a combatant, and none carries a combat controller.
func _check_apart(t: TestContext, handle: Dictionary, civilians: Array) -> void:
	var combatants: Array = handle["combatants"]
	t.expect_eq(combatants.size(), 2, "the combatants are the two NPCs of the sides")
	for civilian: Node in civilians:
		t.check(not combatants.has(civilian), "%s is no combatant" % civilian.name)
		t.check(
			TestContext.controller_of(civilian, &"current_act") == null,
			"%s has no combat brain" % civilian.name,
		)
		t.expect_eq(civilian.get("faction"), &"civilian", "%s's faction" % civilian.name)
