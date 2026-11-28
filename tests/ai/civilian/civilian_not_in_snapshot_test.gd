extends GameTest
## #270: Von is told nothing of civilians. A defender sees an intruder and a civilian in its house:
## what it asks Von names the intruder, and never the civilian, which the NPC itself still knows of
## as a contact. Scripted Von.


func describe() -> Dictionary:
	return {
		"name": "Von's snapshot leaves civilians out",
		"description": "A defender with an intruder and a civilian in view: its requests name the "
			+ "intruder, never the civilian.",
		"tags": ["ai", "civilian", "snapshot", "scripted"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.von_script([{ "pick": "stay" }])
	s.actor(&"defender", &"defender", Vector2(200, 250), { "max_health": 1_000_000.0 })
	s.actor(&"intruder", &"puppet", Vector2(550, 180), { "faction": &"invader" })
	s.actor(&"passerby", &"civilian", Vector2(550, 320))


func run(t: TestContext) -> void:
	var brain := t.controller(&"defender", &"known_contacts_for_display")
	var knows := func() -> bool: return brain.known_contacts_for_display().size() == 2
	if not t.require(await t.until(knows, 3.0), "premise: the defender knows of both"):
		return
	var told := func() -> bool: return DecisionStub.requests.any(
		func(r: Dictionary) -> bool: return String(r["state"]).contains("intruder"),
	)
	if not t.require(await t.until(told, 8.0), "premise: Von is told of the intruder"):
		return
	await t.seconds(2.0)
	for request: Dictionary in DecisionStub.requests:
		var said: String = "%s %s %s" % [request["state"], request["question"], request["options"]]
		if not t.check(not said.contains("passerby"), "a request names the civilian: %s" % said):
			return
