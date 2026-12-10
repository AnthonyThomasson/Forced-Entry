extends GameTest
## #270, docs/civilians.md: how a civilian off the walkway gets back onto it: by no building, by no
## side something seals, never setting out over a road from where nothing is open, and straight back
## when it is thrown off the edge it walks. Walked on grounds of the test's own, laid on an open
## stretch of a district's road.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## A ring's half length along the road.
const HALF := 80.0
## The seeds the way back past a seal is walked with.
const SEEDS := [1, 2, 3, 4, 5, 6]


func describe() -> Dictionary:
	return {
		"name": "A civilian finds its way back onto the walkway",
		"description": "A civilian off the graph goes round no building, down no sealed side, "
			+ "waits where nothing is open, and walks back to the edge it was thrown off.",
		"tags": ["ai", "civilian", "district", "walkway", "navigation"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	await _round_a_building(t, at)
	await _the_open_way(t, at)
	await _boxed_in(t, at)
	await _after_a_throw(t, at)


## The nearest side lies through a building: it takes another and never enters it.
func _round_a_building(t: TestContext, at: Transform2D) -> void:
	var ground := Ground.of(
		at,
		[Vector2(-HALF, 50), Vector2(HALF, 50), Vector2(HALF, -80), Vector2(-HALF, -80)],
		[0, 0, 0, 0],
		[[0, 1], [1, 2], [2, 3], [3, 0]],
	)
	var body := at * Rect2(-HALF * 0.6, 15, HALF * 1.2, 20)
	ground.buildings.assign([body])
	var civ := Ground.put(t, &"civ", ground, at.origin, 5)
	var inside := { "ever": false }
	# It reaches one of the three other sides first.
	var back := func() -> bool:
		inside["ever"] = inside["ever"] or body.has_point(civ.global_position)
		var local := Ground.local(at, civ)
		return absf(local.x) > HALF - 5.0 or local.y < -70.0
	t.check(await t.until(back, 8.0), "it takes another side (at %s)" % Ground.local(at, civ))
	t.check(not inside["ever"], "it never enters the building")


## Its side is sealed one way along: whatever it would draw, it sets off the other.
func _the_open_way(t: TestContext, at: Transform2D) -> void:
	var ground := Ground.of(
		at, [Vector2(-HALF * 1.5, 0), Vector2(HALF * 1.5, 0)], [0, 0], [[0, 1]],
	)
	ground.solids.assign([at * Rect2(30, -60, 20, 120)])
	for walk_seed: int in SEEDS:
		var civ := Ground.put(t, &"civ", ground, at.origin, walk_seed)
		var most := { "x": 0.0 }
		var away := func() -> bool:
			var x := Ground.local(at, civ).x
			most["x"] = maxf(most["x"], x)
			return x < -30.0
		t.check(await t.until(away, 4.0), "seed %d sets off the open way" % walk_seed)
		t.check(most["x"] < 8.0, "seed %d never made for the seal (%.0f)" % [walk_seed, most["x"]])
	# One that stands just in the margin round it walks out of that.
	var near := Ground.put(t, &"civ", ground, at * Vector2(24, 0), 5)
	var out := func() -> bool: return Ground.local(at, near).x < -30.0
	t.check(await t.until(out, 5.0), "out of the margin (at %s)" % Ground.local(at, near))


## Sealed both ways on its side, past where it may step round, and a way over a road starting
## close by: it stands where it is, and sets off along its side once a way opens.
func _boxed_in(t: TestContext, at: Transform2D) -> void:
	var ground := Ground.of(
		at,
		[Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(0, -40), Vector2(0, -150)],
		[0, 0, 0, 1],
		[[0, 1], [2, 3]],
	)
	ground.solids.assign([at * Rect2(-60, -100, 20, 200), at * Rect2(40, -100, 20, 200)])
	var civ := Ground.put(t, &"civ", ground, at.origin, 5)
	await t.seconds(4.0)
	var stood := Ground.local(at, civ)
	t.check(stood.length() < 8.0, "it stands between the seals (at %s)" % stood.round())
	ground.solids.clear()
	var off := func() -> bool: return absf(Ground.local(at, civ).x) > 30.0
	t.check(await t.until(off, 5.0), "it sets off once a way opens (at %s)" % Ground.local(at, civ))


## Thrown well off the edge it walks, it walks straight back before it goes on.
func _after_a_throw(t: TestContext, at: Transform2D) -> void:
	var ground := Ground.of(
		at, [Vector2(HALF * 2.0, -50), Vector2(-HALF * 2.0, -50)], [0, 0], [[0, 1]],
	)
	var civ := Ground.put(t, &"civ", ground, at * Vector2(HALF, -50), 5)
	t.controller(&"civ", &"head_for").head_for(0, 1)
	# Long enough to be past the way's first points: the next is far along.
	await t.seconds(4.0)
	var was := Ground.local(at, civ).x
	t.check(was < HALF * 0.4, "premise: it has walked a way along (x %.0f)" % was)
	var from := Vector2(was, 70.0)
	civ.global_position = at * from
	await t.seconds(1.0)
	var moved := Ground.local(at, civ) - from
	t.check(
		moved.y < -30.0 and absf(moved.x) < absf(moved.y) * 0.5,
		"it walks straight back to its edge (moved %s)" % moved.round(),
	)
