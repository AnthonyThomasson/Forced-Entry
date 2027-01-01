extends GameTest
## #343, docs/civilians.md CV3, CV5: a civilian on its way back to the walkway goes round what is
## solid, as it does along it. One has a bin on the straight line to the walkway, one a bin
## standing on the point it heads for: each gets there, and neither bin is touched.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The walkway, one straight sidewalk edge across the arena, and how far off it each starts.
const LINE := 450.0
const START := 150.0
## Where the bin in the way stands, and the bin on the point headed for.
const IN_THE_WAY := Vector2(250, 300)
const ON_THE_LINE := Vector2(550, LINE)
## It is on the walkway again this near (px) the line (the spec's `stray`).
const ON_FOOT := 38.0
## A bin that has moved this far (px) was walked into.
const MOVED := 0.5
const SECONDS := 20.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walking back to the walkway goes round a bin",
		"description": "Two civilians walk back to a walkway, one with a bin on the straight line "
			+ "to it and one with a bin on the point it heads for: neither bin moves.",
		"tags": ["ai", "civilian", "walkway"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 600))
	s.object(&"way", "street_bin", IN_THE_WAY)
	s.object(&"there", "street_bin", ON_THE_LINE)
	s.actor(&"past", &"civilian", Vector2(IN_THE_WAY.x, START))
	s.actor(&"onto", &"civilian", Vector2(ON_THE_LINE.x, START))


func run(t: TestContext) -> void:
	var ground := Ground.graph([Vector2(60, LINE), Vector2(740, LINE)], [[1], [0]], [0, 0])
	var bins: Array = [t.object(&"way"), t.object(&"there")]
	ground.solids.assign(Ground.footprints(t, bins))
	if not t.require(ground.solids.size() == 2, "premise: both bins are solid"):
		return
	var stood: Array = bins.map(func(bin: Node2D) -> Vector2: return bin.global_position)
	var civs: Array = [t.actor(&"past"), t.actor(&"onto")]
	for k in 2:
		Ground.put(t, [&"past", &"onto"][k], ground, civs[k].global_position, k + 1)
	for civ: Node2D in civs:
		var back := func() -> bool: return absf(civ.global_position.y - LINE) <= ON_FOOT
		t.check(
			await t.until(back, SECONDS),
			"%s gets back to the walkway (at %s)" % [civ.name, civ.global_position.round()],
		)
	await t.seconds(3.0)
	for k in 2:
		var moved: float = (bins[k] as Node2D).global_position.distance_to(stood[k])
		t.check(moved < MOVED, "%s is not walked into (moved %.1f px)" % [bins[k].name, moved])
