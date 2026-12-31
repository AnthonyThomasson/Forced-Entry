extends GameTest
## #270, docs/civilians.md CV9: a civilian a lone house's match places never flees into the house.

const Lone := preload("res://tests/_ai/civilian_lone_house_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A lone house match's civilian never flees into the house",
		"description": "The civilian a lone-house match places, shot at from the street side of "
			+ "the open front door, runs, and never into the house.",
		"tags": ["ai", "civilian", "flight", "match"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.house(7, "garage_home", Vector2(1000, 1000))
	s.von_down()
	s.declared_match({ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 1 })


func run(t: TestContext) -> void:
	var civilians: Array = t.world.match_handle.crowd.civilians
	if not t.require(civilians.size() == 1, "premise: the match places a civilian"):
		return
	await t.frames(5)
	await Lone.run(t, civilians[0] as Node2D)
