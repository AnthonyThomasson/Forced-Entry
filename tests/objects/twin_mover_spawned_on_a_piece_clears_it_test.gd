extends GameTest
## A character or a vehicle spawned onto a free piece moves the piece clear of it (interface 29,
## ADR 0014): a box asleep where each is then placed, 10 px into where it will stand, is moved off
## it within a few frames of the world starting, while the character and the car stay where they
## were put. Without the rule the box lies still (and the character's walk steps out of it
## instead).

const WALKER_AT := Vector2(250, 150)
const CAR_AT := Vector2(650, 300)
## The car's half width (px): its side at rotation 0 is this far off its middle along y.
const CAR_HALF_WIDTH := 55.0
## The character's radius (px).
const WALKER_RADIUS := 14.0
const SIDE := 40.0
## How far (px) each box starts into what is placed on it, and how little of it may be left: the
## box moves all but that, and the mover no more than that.
const INTO := 10.0
const LEFT := 2.0
const BESIDE_WALKER := Vector2(WALKER_RADIUS + SIDE * 0.5 - INTO, 0.0)
const BESIDE_CAR := Vector2(0.0, CAR_HALF_WIDTH + SIDE * 0.5 - INTO)
const BOX := {
	"name": "box", "shape": "rect", "size": Vector2(SIDE, SIDE), "color": Color.GRAY,
	"weight": 20.0,
}


func describe() -> Dictionary:
	return {
		"name": "A character or a car spawned on a piece moves the piece clear",
		"description": "A box lies where a character, and another where a car, is then placed: "
			+ "each box is moved out of the way within a few frames; the mover stays.",
		"tags": ["twins", "3d", "furniture", "vehicle", "character", "settle"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.object(&"by_walker", BOX, WALKER_AT + BESIDE_WALKER)
	s.object(&"by_car", BOX, CAR_AT + BESIDE_CAR)
	s.actor(&"walker", &"puppet", WALKER_AT)
	s.vehicle(&"car", &"car", CAR_AT)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.frames(3)
	var walker := t.actor(&"walker") as Node2D
	var car := t.vehicle(&"car") as Node2D
	if not t.require(walker != null and car != null, "premise: both were placed"):
		return
	_check_moved_off(t, &"by_walker", WALKER_AT + BESIDE_WALKER, walker, WALKER_AT)
	_check_moved_off(t, &"by_car", CAR_AT + BESIDE_CAR, car, CAR_AT)


## The box `id`, put at `box_at`, was moved away from `mover`, put at `mover_at`, which stayed.
func _check_moved_off(
	t: TestContext, id: StringName, box_at: Vector2, mover: Node2D, mover_at: Vector2,
) -> void:
	var box := t.object(id) as Node2D
	var away := (box_at - mover_at).normalized()
	var moved := (box.global_position - box_at).dot(away)
	t.check(
		moved > INTO - LEFT,
		"%s: the box was moved off the %s (%.1f px)" % [id, mover.name, moved],
	)
	t.expect_near(mover.global_position.distance_to(mover_at), 0.0, LEFT, "%s stayed" % mover.name)
