extends GameTest
## #296, docs/civilians.md CV5: a civilian whose straight way to every sidewalk edge crosses a
## parking lot does not stand for ever: it takes the nearest edge across a lot's floor, as one put
## on a lot walks out of it.

## The block's ring, a square a civilian walks round.
const SIDE := 2000.0
## Where it stands, in the middle: each of the four edges is SIDE / 2 away, straight N, E, S or W.
const AT := Vector2(1000, 1000)
## A lot between it and each edge, so no straight way to one is clear.
const LOTS: Array[Rect2] = [
	Rect2(900, 400, 200, 300),
	Rect2(1300, 900, 300, 200),
	Rect2(900, 1300, 200, 300),
	Rect2(400, 900, 300, 200),
]
## It has reached the ring when it is this near (px) an edge.
const AT_RING := 40.0
const SECONDS := 50.0


func describe() -> Dictionary:
	return {
		"name": "A civilian shut in by parking lots crosses one to the ring",
		"description": "A civilian with a lot on every straight way to the ring's four edges still "
			+ "walks to the ring, across a lot's floor.",
		"tags": ["ai", "civilian", "walkway", "parking"],
		"timeout": 80.0,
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
		"blocks": PackedInt32Array([0, 0, 0, 0]), "buildings": [], "lots": LOTS, "solids": [],
	}
	var civ: Node2D = t.actor(&"civ")
	t.controller(&"civ", &"walk_on").walk_on(ground, 1)
	civ.global_position = AT
	var at_ring := func() -> bool:
		var p := civ.global_position
		return minf(minf(p.x, SIDE - p.x), minf(p.y, SIDE - p.y)) < AT_RING
	t.check(
		await t.until(at_ring, SECONDS),
		"it walks to the ring across a lot (at %s)" % civ.global_position.round(),
	)
