extends GameTest
## #270, docs/civilians.md CV9: in a lone house's test world too, no flight goes into the house.
## The civilian is bound by the test world's own path (`MatchBuilder.bind_civilians`).

const Lone := preload("res://tests/_ai/civilian_lone_house_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian of a lone house never flees into it",
		"description": "Shot at from the street side of a lone house's open front door, a "
			+ "civilian runs, and never into the house.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.house(7, "garage_home", Vector2(1000, 1000))
	s.actor(&"civ", &"civilian", Vector2(100, 100))


func run(t: TestContext) -> void:
	await t.frames(5)
	await Lone.run(t, t.actor(&"civ") as Node2D)
