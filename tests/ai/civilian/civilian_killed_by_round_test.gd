extends GameTest
## #270: a civilian can be killed by a round like anyone. A puppet empties its pistol into a
## civilian standing in the arena.

const SHOTS := 8


func describe() -> Dictionary:
	return {
		"name": "A civilian is killed by rounds",
		"description": "A puppet shoots a standing civilian until it dies.",
		"tags": ["ai", "civilian", "projectile", "character"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 400))
	s.actor(&"shooter", &"puppet", Vector2(200, 200), { "start_slot": 3 })
	s.actor(&"civ", &"civilian", Vector2(500, 200))


func run(t: TestContext) -> void:
	var shooter := t.puppet(&"shooter")
	var civ := t.actor(&"civ")
	await t.frames(5)
	shooter.aim_at(civ)
	await t.seconds(0.5)
	for i in SHOTS:
		if civ.health.is_dead:
			break
		shooter.shoot()
		await t.seconds(0.5)
	t.check(t.happened(&"shot"), "premise: the shooter fired")
	if not t.require(
		civ.health.is_dead,
		"the civilian is killed (health %.0f)" % civ.health.current,
	):
		return
	var deaths := t.events_of(&"death", func(d: Dictionary) -> bool: return d["character"] == civ)
	t.expect_eq(deaths.size(), 1, "it dies once, as any character does")
