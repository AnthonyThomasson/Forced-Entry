extends GameTest
## #270: a defender, hostile to an intruder inside the house and to whoever attacks it, never takes
## a civilian so: not for standing in its house in plain view, and not for a round of theirs that
## hits it. The civilian here is a puppet of the civilians' faction (a real one carries nothing),
## so it can fire the stray round. Scripted Von.


func describe() -> Dictionary:
	return {
		"name": "A defender marks no civilian hostile by trespass or a stray hit",
		"description": "A character of the civilian faction in the defender's house, in view, then "
			+ "shooting it: the defender knows of it, never as a hostile, and does not fire back.",
		"tags": ["ai", "civilian", "perception", "hostility", "scripted"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.von_script([{ "pick": "stay" }])
	s.actor(
		&"defender", &"defender", Vector2(200, 250), { "max_health": 1_000_000.0 }
	)
	s.actor(
		&"civ", &"puppet", Vector2(550, 250), { "faction": &"civilian", "start_slot": 3 }
	)


func run(t: TestContext) -> void:
	var brain := t.controller(&"defender", &"known_contacts_for_display")
	var knows := func() -> bool: return not brain.known_contacts_for_display().is_empty()
	if not t.require(await t.until(knows, 3.0), "premise: the defender sees the intruder"):
		return
	t.check(not _hostile(brain), "standing in its house, the civilian is no hostile")
	var civ := t.puppet(&"civ")
	civ.aim_at(t.actor(&"defender"))
	await t.seconds(0.5)
	civ.shoot()
	var hit_it := func(d: Dictionary) -> bool: return d.get("victim") == t.actor(&"defender")
	if not t.require(
			await t.until(func() -> bool: return not t.events_of(&"hit", hit_it).is_empty(), 2.0),
			"premise: its round hits the defender",
	):
		return
	await t.seconds(2.0)
	t.check(not _hostile(brain), "hit by it, the defender still holds it as no hostile")
	var fired := func(d: Dictionary) -> bool: return d.get("attacker") == t.actor(&"defender")
	t.check(t.events_of(&"shot", fired).is_empty(), "and never fires back")


## Whether any contact of `brain`'s is hostile.
func _hostile(brain: Node) -> bool:
	return brain.known_contacts_for_display().any(
		func(c: Dictionary) -> bool: return c["hostile"],
	)
