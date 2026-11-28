extends GameTest
## #270, docs/civilians.md CV8: shooting past its hearing range (900 px) does nothing to a
## civilian; the same shot from within it does.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(200, 300)
const FAR := Vector2(1200, 300)
const NEAR := Vector2(900, 300)


func describe() -> Dictionary:
	return {
		"name": "A civilian does not hear a shot past its range",
		"description": "A shot 1000 px off leaves a civilian standing; one 700 px off does not.",
		"tags": ["ai", "civilian", "flight", "hearing"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1800, 600))
	s.actor(&"civ", &"civilian", START)
	s.actor(&"far", &"puppet", FAR, { "start_slot": 3 })
	s.actor(&"near", &"puppet", NEAR, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var far: Vector2 = await Flight.shot(t, &"far", FAR + Vector2(300, 0))
	t.require(far.distance_to(START) > 900.0, "premise: a shot past 900 px")
	await t.seconds(3.0)
	t.check(civ.movement.posture() == &"stand", "still standing")
	t.check(civ.global_position.distance_to(START) < 2.0, "where it was")
	var near: Vector2 = await Flight.shot(t, &"near", NEAR + Vector2(300, 0))
	t.require(near.distance_to(START) < 900.0, "premise: a shot within 900 px")
	var gone := func() -> bool: return civ.global_position.distance_to(START) > 50.0
	t.check(await t.until(gone, 3.0), "the nearer shot sends it off")
