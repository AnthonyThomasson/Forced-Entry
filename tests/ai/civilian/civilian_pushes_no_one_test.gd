extends GameTest
## #270, docs/civilians.md: a civilian never walks on into someone it is up against: with one
## ahead to step round and another touching it on that side, it shoves neither.

## The edge walked, east along the middle of an open floor.
const FROM := Vector2(200, 400)
const TO := Vector2(800, 400)
## Where it stands, on its own side of the line, and where the two do: one ahead on its right, one
## at its left shoulder.
const AT := Vector2(300, 417)
const AHEAD := AT + Vector2(46, 6)
const BESIDE := AT + Vector2(4, -29)


func describe() -> Dictionary:
	return {
		"name": "A civilian pushes no one",
		"description": "A civilian with one ahead and one at its shoulder shoves neither.",
		"tags": ["ai", "civilian", "walkway", "steering"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 800))
	s.actor(&"civ", &"civilian", Vector2(100, 100))
	s.actor(&"ahead", &"puppet", AHEAD)
	s.actor(&"beside", &"puppet", BESIDE)


func run(t: TestContext) -> void:
	var walker: Node = t.controller(&"civ", &"walk_on")
	walker.walk_on(
		{
			"nodes": PackedVector2Array([FROM, TO]), "neighbours": [[1], [0]],
			"blocks": PackedInt32Array([0, 0]), "buildings": [], "solids": [],
		},
		1,
	)
	var civ: Node2D = t.actor(&"civ")
	civ.global_position = AT
	walker.head_for(0, 1)
	await t.seconds(2.0)
	for pair: Array in [[&"ahead", AHEAD], [&"beside", BESIDE]]:
		var moved: float = t.actor(pair[0]).global_position.distance_to(pair[1])
		t.check(moved < 3.0, "the one %s was not shoved (%.1f px)" % [pair[0], moved])
