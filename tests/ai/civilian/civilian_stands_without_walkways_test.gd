extends GameTest
## #270, docs/civilians.md: in a world with no walkway graph (one that is no district) a civilian
## stands where it is.


func describe() -> Dictionary:
	return {
		"name": "A civilian with no walkways stands",
		"description": "A civilian in a lone house stays where it stands and asks nothing of its "
			+ "legs.",
		"tags": ["ai", "civilian", "walkway"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.house(3, "garage_home")
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(-200, 200))


func run(t: TestContext) -> void:
	var civ: Node2D = t.actor(&"civ")
	await t.seconds(0.5)
	var from: Vector2 = civ.global_position
	var pushed := 0.0
	var until := t.time + 5.0
	while t.time < until:
		await t.frames(6)
		pushed = maxf(pushed, civ.movement.move_input.length())
	t.check(pushed == 0.0, "it never asks to walk (%.2f)" % pushed)
	var moved: float = civ.global_position.distance_to(from)
	t.check(moved < 1.0, "it stays where it is (%.1f px)" % moved)
