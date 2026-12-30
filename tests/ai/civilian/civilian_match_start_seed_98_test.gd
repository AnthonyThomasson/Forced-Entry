extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: seed 98's district has a stretch of sidewalk shut in between two seals,
## where a civilian would be placed but for the rule against it.
## Re-pinned for #343: the roads west and north of the house are 340 px, not 200, so SHUT, on the
## block past both, lies 140 px further west and north.

const Controller := preload("res://scenes/ai/civilian/civilian_controller.gd")
## A point of that stretch.
const SHUT := Vector2(-668, -718)


func seed_of() -> int:
	return 98


func configure(s: TestSetup) -> void:
	super.configure(s)
	# SHUT is a place in the district without parking lots, nor the blocks grown for loading zones.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.loading", false)


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var ground := CivilianGround.of(
		district, NavBuilder.furniture_holes(district), NavBuilder.OBSTACLE_MARGIN,
	)
	if not t.require(Controller.shut_in(ground, SHUT), "premise: %s is shut in" % SHUT):
		return
	var shut: Array = t.world.match_handle.crowd.civilians.filter(
		func(c: Node2D) -> bool: return Controller.shut_in(ground, c.global_position),
	)
	t.check(
		shut.is_empty(),
		"none was placed shut in: %s" % [shut.map(func(c: Node) -> StringName: return c.name)],
	)
	await super.run(t)
