extends GameTest
## #296, docs/civilians.md CV4, CV5: a civilian shut in by parking lots takes the nearest edge
## across a lot; held up on that way (here a wall of the arena) it gives up, works out a way
## afresh and moves on to another edge rather than butting the same wall.

## The block's ring, a square a civilian walks round, and a lot between it and each edge.
const SIDE := 600.0
const AT := Vector2(300, 285)
const LOTS: Array[Rect2] = [
	Rect2(250, 60, 100, 100),
	Rect2(440, 230, 100, 100),
	Rect2(250, 440, 100, 100),
	Rect2(60, 230, 100, 100),
]
## The arena's top wall stands at y = 250, 35 px above it: the nearest edge, the top one, is not to
## be reached, and where it is held up every other edge is still about as near, and still across a
## lot.
const WALL := 250.0
## It has reached the ring when it is this near (px) one of its other three edges.
const AT_RING := 40.0
const SECONDS := 70.0


func describe() -> Dictionary:
	return {
		"name": "A civilian held up on a way across a lot gives it up and moves on",
		"description": "Shut in by lots, with the nearest edge behind a wall, a civilian gives up "
			+ "the way to it and takes another edge.",
		"tags": ["ai", "civilian", "walkway", "parking"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-100, WALL, SIDE + 200, SIDE + 200))
	s.actor(&"civ", &"civilian", Vector2(100, 400))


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
	var seen := { "top": INF }
	var at_ring := func() -> bool:
		var p := civ.global_position
		seen["top"] = minf(seen["top"], p.y)
		return minf(p.x, SIDE - p.x) < AT_RING or p.y > SIDE - AT_RING
	t.check(
		await t.until(at_ring, SECONDS),
		"it gets to another edge (at %s)" % civ.global_position.round(),
	)
	t.check(seen["top"] > WALL, "it never got past the wall (%.0f)" % seen["top"])
