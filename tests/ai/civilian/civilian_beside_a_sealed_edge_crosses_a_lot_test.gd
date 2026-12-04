extends GameTest
## #296, docs/civilians.md CV5: a civilian off the graph beside a sealed edge whose other near
## edge is off by a parking lot's rim does not stand for ever: where the edges the lots leave it
## are all shut it widens to the nearest edge, lot or no, and walks it.

## The ring's corner is at the origin: the top edge runs along +x, the left one along +y.
const SIDE := 400.0
## It stands 30 px off the top edge and 40 off the left one, both within what it strays to.
const AT := Vector2(40, 30)
## Two seals on the top edge, one each side of it, deep enough to shut the curb too (`escape_out`).
const SEALS: Array[Rect2] = [Rect2(10, -70, 15, 140), Rect2(60, -70, 20, 140)]
## A lot's rim between it and the left edge, so that edge's straight way crosses a lot.
const LOTS: Array[Rect2] = [Rect2(10, 20, 15, 30)]
## It has taken the left edge when it is this far (px) down it.
const DOWN := 150.0
const SECONDS := 20.0


func describe() -> Dictionary:
	return {
		"name": "A civilian beside a sealed edge crosses a lot's rim to an open one",
		"description": "With its only lot-free near edge sealed both ways and the other near "
			+ "edge across a parking lot's rim, a civilian takes that one rather than standing.",
		"tags": ["ai", "civilian", "walkway", "parking"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-200, -200, SIDE + 400, SIDE + 400))
	s.actor(&"civ", &"civilian", Vector2(100, 100))


func run(t: TestContext) -> void:
	var nodes := PackedVector2Array(
		[Vector2.ZERO, Vector2(SIDE, 0), Vector2(SIDE, SIDE), Vector2(0, SIDE)],
	)
	var ground := {
		"nodes": nodes, "neighbours": [[1, 3], [0, 2], [1, 3], [2, 0]],
		"blocks": PackedInt32Array([0, 0, 0, 0]), "buildings": [], "lots": LOTS,
		"solids": SEALS,
	}
	var civ: Node2D = t.actor(&"civ")
	t.controller(&"civ", &"walk_on").walk_on(ground, 1)
	civ.global_position = AT
	var down := func() -> bool: return civ.global_position.y > DOWN
	t.check(
		await t.until(down, SECONDS),
		"it walks down the left edge across the lot's rim (at %s)" % civ.global_position.round(),
	)
