extends GameTest
## Interface 9: `NavWorld.clear_of_furniture(point, margin)`, the one check a spawn keeps its
## distance from furniture by. A point under a solid piece is not clear at any margin; a point
## beside it is clear only of a margin smaller than its distance to the piece's hole (the piece's
## footprint grown by `NavBuilder.OBSTACLE_MARGIN`); a piece moved is seen where it now stands.

const SHELF := Vector2(300, 150)
const ASIDE := Vector2(120, 60)
## Frames a piece moved by hand takes to move its twin.
const TWIN_FRAMES := 10
## How far (px) right of the shelf's hole the near point stands.
const GAP := 30.0


func describe() -> Dictionary:
	return {
		"name": "A point is clear of furniture by its margin",
		"description": "clear_of_furniture refuses a point under a piece, takes a point beside it "
			+ "only with a margin short of the gap, and follows a piece that moves.",
		"tags": ["navigation", "furniture", "spawn"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 300))
	s.switch(&"nav.rebake", false)
	s.object(&"shelf", "bookshelf", SHELF)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav: NavWorld = t.world.match_handle.nav
	var shelf: Node2D = t.object(&"shelf")
	# The bookshelf's own footprint, from its definition, grown as a hole is: nothing read of the
	# carved holes.
	var size: Vector2 = WorldGen.object_definition("bookshelf")["size"]
	var edge := SHELF.x + size.x * 0.5 + NavBuilder.OBSTACLE_MARGIN
	var beside := Vector2(edge + GAP, SHELF.y)
	t.check(not nav.clear_of_furniture(SHELF, 0.0), "under the shelf is not clear")
	t.check(nav.clear_of_furniture(beside, GAP - 2.0), "beside it is clear of a smaller margin")
	t.check(not nav.clear_of_furniture(beside, GAP + 2.0), "and not of a larger one")

	shelf.global_position = ASIDE
	await t.frames(TWIN_FRAMES)
	t.check(nav.clear_of_furniture(SHELF, 20.0), "where the shelf stood is clear once it has gone")
	t.check(not nav.clear_of_furniture(ASIDE, 0.0), "and where it stands now is not")
