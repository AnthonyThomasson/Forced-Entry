extends GameTest
## #270: Von is told of no civilian (CV15). A defender has an intruder and a civilian in front of it
## in its house: what it asks Von names the intruder, and never the civilian. Then the civilian
## stands on its line of fire: the line is told as blocked, by "a bystander". Scripted Von.


func describe() -> Dictionary:
	return {
		"name": "Von's snapshot never names a civilian",
		"description": "A defender with an intruder and a civilian in view: its requests name the "
			+ "intruder, never the civilian; one on its line of fire is a bystander.",
		"tags": ["ai", "civilian", "snapshot", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.von_script([{ "pick": "stay" }])
	s.actor(&"defender", &"defender", Vector2(200, 250), { "health:maximum": 1_000_000.0 })
	s.actor(
		&"intruder", &"puppet", Vector2(550, 180),
		{ "faction": &"invader", "health:maximum": 1_000_000.0 },
	)
	s.actor(&"passerby", &"civilian", Vector2(550, 320))


func run(t: TestContext) -> void:
	var brain := t.controller(&"defender", &"known_contacts_for_display")
	var knows := func() -> bool: return not brain.known_contacts_for_display().is_empty()
	if not t.require(await t.until(knows, 3.0), "premise: the defender sees who stands there"):
		return
	var told := func() -> bool: return _said("intruder")
	if not t.require(await t.until(told, 8.0), "premise: Von is told of the intruder"):
		return
	await t.seconds(2.0)
	if not _never_named(t):
		return
	DecisionStub.requests.clear()
	var defender := t.actor(&"defender")
	var intruder := t.actor(&"intruder")
	var passerby := t.actor(&"passerby")
	# Held midway, wherever the defender goes.
	var blocked := func() -> bool:
		var from: Vector2 = defender.global_position
		passerby.global_position = from.lerp(intruder.global_position, 0.5)
		return _said("is between you and intruder")
	if not t.require(await t.until(blocked, 10.0), "the line is told as blocked"):
		return
	t.check(_said("A bystander is between you and intruder"), "by a bystander")
	_never_named(t)


## Whether any request's state says `words`.
func _said(words: String) -> bool:
	return DecisionStub.requests.any(
		func(r: Dictionary) -> bool: return String(r["state"]).contains(words),
	)


## Check that no request so far names the civilian.
func _never_named(t: TestContext) -> bool:
	for request: Dictionary in DecisionStub.requests:
		var said: String = "%s %s %s" % [request["state"], request["question"], request["options"]]
		if not t.check(not said.contains("passerby"), "a request names the civilian: %s" % said):
			return false
	return true
