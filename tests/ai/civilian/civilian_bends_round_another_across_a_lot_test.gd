extends GameTest
## #343 meets #346, docs/civilians.md CV3: a way back that has to cross a parking lot keeps its bend
## round another out of what is solid all the same. With a piece to its right, where head on it
## would bend, it goes round to the left.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The walkway, one straight sidewalk edge, and where it starts: a lot lies all the way between.
const ENDS := [Vector2.ZERO, Vector2(1000, 0)]
const AT := Vector2(500, 300)
const LOT := Rect2(-200, 60, 1400, 80)
## Another stands still on its line, short of the lot.
const OTHER := Vector2(500, 210)
## A piece along the line's east side, its rim 25 px off it, the length the other stands in.
const PIECE := Rect2(525, 165, 120, 120)
## It has reached the walkway when it is this near (px) the edge.
const AT_EDGE := 40.0
const SECONDS := 30.0


func describe() -> Dictionary:
	return {
		"name": "A civilian crossing a lot on its way back bends clear of what is solid",
		"description": "With a parking lot right across its way back, a civilian meets another "
			+ "standing on its line with a solid piece on its right: it goes round the other side.",
		"tags": ["ai", "civilian", "walkway", "parking", "steering"],
		"timeout": 45.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-200, -200, 1400, 800))
	s.actor(&"civ", &"civilian", Vector2(100, 400))
	s.actor(&"npc", &"puppet", OTHER)


func run(t: TestContext) -> void:
	var ground := Ground.graph(ENDS, [[1], [0]], [0, 0])
	ground.lots.assign([LOT])
	ground.solids.assign([PIECE])
	var civ := Ground.put(t, &"civ", ground, AT, 1)
	var seen := { "on_lot": false, "passed": false, "on_piece": false }
	var at_edge := func() -> bool:
		var p := civ.global_position
		seen["on_lot"] = seen["on_lot"] or LOT.has_point(p)
		seen["on_piece"] = seen["on_piece"] or PIECE.has_point(p)
		seen["passed"] = seen["passed"] or p.y < OTHER.y - 30.0
		return p.y < AT_EDGE
	t.check(
		await t.until(at_edge, SECONDS),
		"it walks up to the walkway past the other (at %s)" % civ.global_position.round(),
	)
	t.check(seen["on_lot"], "premise: its way back crossed the lot")
	t.check(seen["passed"], "it got past the other")
	t.check(not seen["on_piece"], "its bend never took it onto the piece")
