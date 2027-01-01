extends GameTest
## #343, docs/civilians.md CV3, CV5: going round one bin on its way back to the walkway, a
## civilian walks into no other. One bin stands on the line it heads for and one beside the way to
## it, so the second must be passed on the side away from where the civilian is going.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The walkway, one straight sidewalk edge across the arena, and where the civilian starts.
const LINE := 450.0
const START := Vector2(400, 150)
## The bin on the line and the bin beside the way.
const ON_THE_LINE := Vector2(396, LINE)
const BESIDE := Vector2(450, 405)
## It is on the walkway again this near (px) the line (the spec's `stray`).
const ON_FOOT := 38.0
## A bin that has moved this far (px) was walked into.
const MOVED := 0.5
const SECONDS := 20.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walking back to the walkway between two bins touches neither",
		"description": "With one bin on the point it heads for and one beside the way there, a "
			+ "civilian gets back to the walkway and neither bin moves.",
		"tags": ["ai", "civilian", "walkway"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 600))
	s.object(&"there", "street_bin", ON_THE_LINE)
	s.object(&"beside", "street_bin", BESIDE)
	s.actor(&"civ", &"civilian", START)


func run(t: TestContext) -> void:
	var ground := Ground.graph([Vector2(60, LINE), Vector2(740, LINE)], [[1], [0]], [0, 0])
	var bins: Array = [t.object(&"there"), t.object(&"beside")]
	ground.solids.assign(Ground.footprints(t, bins))
	if not t.require(ground.solids.size() == 2, "premise: both bins are solid"):
		return
	var stood: Array = bins.map(func(bin: Node2D) -> Vector2: return bin.global_position)
	var civ := Ground.put(t, &"civ", ground, START, 1)
	var back := func() -> bool: return absf(civ.global_position.y - LINE) <= ON_FOOT
	t.check(
		await t.until(back, SECONDS),
		"it gets back to the walkway (at %s)" % civ.global_position.round(),
	)
	await t.seconds(3.0)
	for k in 2:
		var moved: float = (bins[k] as Node2D).global_position.distance_to(stood[k])
		t.check(moved < MOVED, "%s is not walked into (moved %.1f px)" % [bins[k].name, moved])
