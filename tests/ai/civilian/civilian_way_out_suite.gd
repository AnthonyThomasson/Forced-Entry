extends UnitSuite
## Native unit suite (pure logic) for the way a civilian went in (`civilian_way_out.gd`,
## docs/civilians.md CV12): it starts afresh while the civilian is further than 32 px from every
## building, and is kept from there on in. It is noted every frame of every civilian and measures
## the buildings only when it may be near one, so it is held to that rule along a long walk with
## jumps in it.

const WayOut := preload("res://scenes/ai/civilian/civilian_way_out.gd")
## CV12's distance clear of a building (px).
const CLEAR := 32.0
const BUILDINGS: Array[Rect2] = [
	Rect2(0.0, 0.0, 200.0, 200.0), Rect2(420.0, 40.0, 100.0, 300.0), Rect2(80.0, 380.0, 60.0, 60.0),
]
const STEPS := 6000
## The walk is clear of the buildings at least `SOME` steps, and near one at least as often.
const SOME := 500
const MOST := STEPS - SOME
const SEED := 296


func test_the_way_in_starts_afresh_while_clear_of_every_building() -> void:
	var out := WayOut.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var at := Vector2(580.0, 480.0)
	var last_clear := at
	var clear_steps := 0
	for step in STEPS:
		# Mostly short steps, now and then a jump.
		var stride := 400.0 if step % 97 == 0 else 6.0
		at += Vector2(rng.randf_range(-stride, stride), rng.randf_range(-stride, stride))
		at = at.clamp(Vector2(-100.0, -100.0), Vector2(580.0, 480.0))
		out.note(at, BUILDINGS)
		var clear := not BUILDINGS.any(
			func(body: Rect2) -> bool: return body.grow(CLEAR).has_point(at),
		)
		var way: PackedVector2Array = out._back(BUILDINGS)
		if clear:
			clear_steps += 1
			last_clear = at
			assert_array(way).override_failure_message(
				"step %d: clear at %s, the way starts there" % [step, at],
			).is_equal(PackedVector2Array([at]))
		elif not way.is_empty():
			assert_vector(way[way.size() - 1]).override_failure_message(
				"step %d: near a building, the way starts where it was last clear" % step,
			).is_equal(last_clear)
	# Premise: the walk is clear of the buildings some of the time and near them some of it.
	assert_int(clear_steps).is_between(SOME, MOST)
