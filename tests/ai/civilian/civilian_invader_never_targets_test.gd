extends GameTest
## #270: an invader, which takes every non-ally it sees as hostile, never takes a civilian so. A
## civilian stands in plain view in front of an invader: the invader sees it, holds it as no
## hostile and fires no shot. Scripted Von.


func describe() -> Dictionary:
	return {
		"name": "An invader that sees a civilian never targets it",
		"description": "An invader (hostile on sight) with a civilian in plain view: it knows of "
			+ "it, not as a hostile, and does not shoot.",
		"tags": ["ai", "civilian", "perception", "hostility", "scripted"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.von_script([])
	s.actor(&"invader", &"invader", Vector2(200, 250))
	s.actor(&"civ", &"civilian", Vector2(550, 250))


func run(t: TestContext) -> void:
	var brain := t.controller(&"invader", &"known_contacts_for_display")
	var civ := t.actor(&"civ")
	var knows := func() -> bool: return not brain.known_contacts_for_display().is_empty()
	if not t.require(await t.until(knows, 3.0), "premise: the invader sees the civilian"):
		return
	await t.seconds(4.0)
	t.check(not t.happened(&"shot"), "it never fires")
	t.check(civ.health == civ.max_health, "the civilian is unhurt")
	var contacts: Array = brain.known_contacts_for_display()
	t.check(
		contacts.size() == 1 and not contacts[0]["hostile"],
		"it still knows the civilian, as no hostile",
	)
