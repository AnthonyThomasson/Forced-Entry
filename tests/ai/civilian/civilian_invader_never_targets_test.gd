extends GameTest
## #270: no NPC takes note of a civilian by sight, an invader (which takes every non-ally it sees as
## hostile) among them. A civilian and one of the invader's own side stand in plain view in front of
## it: it knows of its ally, never of the civilian, and fires no shot. Scripted Von.


func describe() -> Dictionary:
	return {
		"name": "An invader takes no note of a civilian in front of it",
		"description": "An invader (hostile on sight) with an ally and a civilian in plain view: "
			+ "its contacts name the ally alone, and it does not shoot.",
		"tags": ["ai", "civilian", "perception", "hostility", "scripted"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.von_script([])
	s.actor(&"invader", &"invader", Vector2(200, 250))
	s.actor(&"civ", &"civilian", Vector2(550, 250))
	s.actor(&"ally", &"puppet", Vector2(550, 150), { "faction": &"invader" })


func run(t: TestContext) -> void:
	var brain := t.controller(&"invader", &"known_contacts_for_display")
	var civ := t.actor(&"civ")
	var knows := func() -> bool: return not brain.known_contacts_for_display().is_empty()
	if not t.require(await t.until(knows, 3.0), "premise: the invader sees who stands there"):
		return
	await t.seconds(4.0)
	t.check(not t.happened(&"shot"), "it never fires")
	t.check(civ.health.current == civ.health.maximum, "the civilian is unhurt")
	var names: Array = brain.known_contacts_for_display().map(
		func(c: Dictionary) -> String: return c["name"],
	)
	t.check(names == ["ally"], "its contacts are the ally alone (%s)" % [names])
