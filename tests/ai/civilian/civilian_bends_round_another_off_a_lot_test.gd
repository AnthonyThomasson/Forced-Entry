extends GameTest
## #296, docs/civilians.md CV3, CV5: on its straight way back to the sidewalk a civilian bends round
## another in its way, and the bend never takes it onto a parking lot's floor: with a lot to its
## right, where head on it would bend, it goes round to the left.

## The block's ring, a square a civilian walks round.
const SIDE := 1000.0
## It stands 300 px below the top edge and walks straight up to it.
const AT := Vector2(500, 300)
## Another stands still on its line, 100 px up.
const OTHER := Vector2(500, 200)
## A lot along the line's east side, its rim 25 px off it, the length the other stands in.
const LOT := Rect2(525, 100, 300, 200)
## It has reached the ring when it is this near (px) the top edge.
const AT_RING := 40.0
const SECONDS := 40.0


func describe() -> Dictionary:
	return {
		"name": "A civilian's bend round another keeps it off a parking lot",
		"description": "On its straight way back to the ring, a civilian meets another standing "
			+ "on its line with a lot beside it on its right: it goes round the other side.",
		"tags": ["ai", "civilian", "walkway", "parking", "steering"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-200, -200, SIDE + 400, SIDE + 400))
	s.actor(&"civ", &"civilian", Vector2(100, 100))
	s.actor(&"npc", &"puppet", OTHER)


func run(t: TestContext) -> void:
	var nodes := PackedVector2Array(
		[Vector2.ZERO, Vector2(SIDE, 0), Vector2(SIDE, SIDE), Vector2(0, SIDE)],
	)
	var ground := {
		"nodes": nodes, "neighbours": [[1, 3], [0, 2], [1, 3], [2, 0]],
		"blocks": PackedInt32Array([0, 0, 0, 0]), "buildings": [], "lots": [LOT], "solids": [],
	}
	var civ: Node2D = t.actor(&"civ")
	t.controller(&"civ", &"walk_on").walk_on(ground, 1)
	civ.global_position = AT
	var seen := { "on_lot": false, "passed": false }
	var at_ring := func() -> bool:
		var p := civ.global_position
		seen["on_lot"] = seen["on_lot"] or LOT.has_point(p)
		seen["passed"] = seen["passed"] or p.y < OTHER.y - 30.0
		return p.y < AT_RING
	t.check(
		await t.until(at_ring, SECONDS),
		"it walks up to the ring past the other (at %s)" % civ.global_position.round(),
	)
	t.check(seen["passed"], "it got past the other")
	t.check(not seen["on_lot"], "its bend never took it onto the lot")
