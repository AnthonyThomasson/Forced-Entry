extends GameTest
## A free piece spawned overlapping another is settled clear (interface 29, ADR 0014): a crate is
## spawned 10 px into a resting one, both asleep, and within a few frames the newcomer stands
## beside it, moved straight out the shortest way, while the resting one has not moved. Nothing but
## the settle rule moves a sleeping piece that fast.

const Piece := preload("res://tests/_objects/piece_probe.gd")
const AT := Vector2(300, 250)
const SIDE := 40.0
## How far (px) the newcomer starts into the resting box, and how little of it may be left.
const INTO := 10.0
const LEFT := 2.0
## How far (px) a box that is not to move may drift.
const STILL := 0.5
const BOX := {
	"name": "box", "shape": "rect", "size": Vector2(SIDE, SIDE), "color": Color.GRAY,
	"weight": 20.0,
}


func describe() -> Dictionary:
	return {
		"name": "A piece spawned into another is settled clear of it",
		"description": "A box spawned 10 px into a resting one moves out the shortest way "
			+ "within a few frames; the resting one stays.",
		"tags": ["twins", "3d", "furniture", "settle"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 500))
	s.object(&"resting", BOX, AT)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	var resting := t.object(&"resting") as Node2D
	await Piece.settle(t, resting, 5.0)
	if not t.require(Piece.asleep(resting), "premise: the first box is asleep"):
		return
	var spot := AT + Vector2(SIDE - INTO, 2.0)
	var newcomer := ObjectFactory.spawn(BOX, t.world.house.to_local(spot), t.world.house) as Node2D
	await t.frames(3)
	var apart := newcomer.global_position - resting.global_position
	t.check(
		maxf(absf(apart.x), absf(apart.y)) > SIDE - LEFT,
		"the new box stands clear of the first (%s apart)" % apart,
	)
	t.expect_near(newcomer.global_position.y, spot.y, STILL, "it moved out the shortest way")
	t.expect_near(resting.global_position.distance_to(AT), 0.0, STILL, "the first box stayed")
