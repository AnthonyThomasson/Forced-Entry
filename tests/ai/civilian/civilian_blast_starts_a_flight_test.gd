extends GameTest
## #270, docs/civilians.md CV8: a grenade's burst within earshot starts a flight, away from its
## centre.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(900, 300)
const BURST := Vector2(1300, 300)


func describe() -> Dictionary:
	return {
		"name": "A blast sends a civilian running",
		"description": "A burst 400 px east of a civilian: it runs west and crouches.",
		"tags": ["ai", "civilian", "flight", "grenade"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1800, 600))
	s.actor(&"civ", &"civilian", START)


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(10)
	t.require(civ.posture.stance() == &"stand", "premise: it stands")
	Explosion.stun(BURST, t.world, null, BlastSpec.new())
	var seen: Dictionary = await Flight.until_hidden(t, civ, BURST, 15.0)
	t.check(seen["ran"], "it runs")
	t.check(civ.global_position.x < START.x - 150.0, "away: %s" % civ.global_position.round())
	t.check(seen["least"] >= START.distance_to(BURST) - 6.0, "never toward the burst")
	t.check(seen["hidden"], "then crouches")
