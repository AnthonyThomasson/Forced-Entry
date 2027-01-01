extends GameTest
## #343 meets #346 (docs/civilians.md CV3, CV19): one way back to the walkway goes round stopped
## vehicles and solid things together. A car and a van stand end to end across the way, so far that
## the way round them alone is over 200 px longer than the straight one, with a bin on that way:
## what solid things may add is counted past the way round the vehicles.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
## The walkway, one straight sidewalk edge across the arena, and where the civilian starts.
const LINE := 550.0
const START := Vector2(600, 100)
## A car (220 long) and a van (260) nose to tail across the way: x 370 to 860, 10 px between them.
const CAR := Vector2(480, 330)
const VAN := Vector2(730, 330)
## On the way round the car's end to the walkway.
const BIN := Vector2(475, 465)
## It is on the walkway again this near (px) the line (the spec's `stray`).
const ON_FOOT := 38.0
## A bin that has moved this far (px) was walked into.
const MOVED := 0.5
const SECONDS := 30.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walking back goes round parked vehicles and a bin",
		"description": "With a car and a van across its way back to the walkway and a bin on the "
			+ "way round them, a civilian gets there touching none of the three.",
		"tags": ["ai", "civilian", "walkway", "vehicle"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 700))
	s.object(&"bin", "street_bin", BIN)
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))
	s.vehicle(&"van", &"van", Vector2(-3000, -2600))
	s.actor(&"civ", &"civilian", Vector2(100, 100))


func run(t: TestContext) -> void:
	await Cars.park(t, Transform2D.IDENTITY, &"car", CAR, 0.0)
	await Cars.park(t, Transform2D.IDENTITY, &"van", VAN, 0.0)
	await t.seconds(1.5)
	var ground := Ground.graph([Vector2(60, LINE), Vector2(1140, LINE)], [[1], [0]], [0, 0])
	var bin: Node2D = t.object(&"bin")
	ground.solids.assign(Ground.footprints(t, [bin]))
	if not t.require(ground.solids.size() == 1, "premise: the bin is solid"):
		return
	var stood := bin.global_position
	var civ := Ground.put(t, &"civ", ground, START, 1)
	var back := func(p: Vector2) -> bool: return absf(p.y - LINE) <= ON_FOOT
	var seen: Dictionary = await Cars.watch(t, Transform2D.IDENTITY, civ, back, SECONDS)
	t.check(seen["done"], "it gets back to the walkway (at %s)" % civ.global_position.round())
	await t.seconds(2.0)
	t.check(seen["near"] > Cars.AGAINST, "never against a vehicle (%.1f)" % seen["near"])
	t.check(seen["moved"] < 1.0, "neither vehicle shoved (%.1f)" % seen["moved"])
	var moved: float = bin.global_position.distance_to(stood)
	t.check(moved < MOVED, "the bin is not walked into (moved %.1f px)" % moved)
