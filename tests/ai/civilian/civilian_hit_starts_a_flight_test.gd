extends GameTest
## #270, docs/civilians.md CV8 and CV9: a hit on the civilian itself starts a flight, away from the
## way the blow came; with nowhere to hide it runs straight away, then crouches. A punch in an open
## arena.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(700, 300)


func describe() -> Dictionary:
	return {
		"name": "A punched civilian runs straight away",
		"description": "A puppet east of a civilian punches it: the civilian runs west, never "
			+ "east, and crouches.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 600))
	s.actor(&"civ", &"civilian", START)
	s.actor(&"brute", &"puppet", START + Vector2(22, 0), { "start_slot": 2 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	var brute := t.puppet(&"brute")
	brute.aim_at(civ)
	await t.seconds(0.3)
	t.require(civ.movement.posture() == &"stand", "premise: it stands")
	brute.punch()
	var hit := func(d: Dictionary) -> bool: return d.get("victim") == civ
	if not t.require(
			await t.until(func() -> bool: return t.happened(&"hit", hit), 2.0),
			"premise: the punch lands",
	):
		return
	var source := civ.global_position + Vector2(300, 0)
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0)
	t.check(seen["ran"], "it runs")
	t.check(civ.global_position.x < START.x - 150.0, "west, away: %s" % civ.global_position.round())
	t.check(seen["least"] >= START.distance_to(source) - 20.0, "never back toward the blow")
	t.check(seen["hidden"], "then crouches")
