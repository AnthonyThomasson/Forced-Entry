extends GameTest
## Issue #346: a district match with civilians and every bay taken runs as one without vehicles
## does: the civilians get along their sidewalks past the parked cars (`docs/civilians.md` CV19)
## and move none of them. A script error anywhere in it fails the test, as in any test.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const SEED := 7
## More than any district has bays.
const ALL := 10_000
const WALKERS := 100
## How long (game s) they are watched, in steps of `STEP`.
const WATCHED := 20.0
const STEP := 0.5
## A civilian has got along when it has walked this far (px) in that time (most walk some 1400);
## this many may not have (a pause, a wait for another).
const ALONG := 300.0
const HELD_UP := 3
## A civilian this near (px) a vehicle's outline has passed it close by.
const BESIDE := 40.0


func describe() -> Dictionary:
	return {
		"name": "Civilians walk a district full of parked vehicles",
		"description": "District match with 100 civilians and every bay taken: they walk on past "
			+ "the parked cars and none of the cars is moved.",
		"tags": ["ai", "match", "civilian", "vehicle", "parking", "district"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()


func run(t: TestContext) -> void:
	var world := Node2D.new()
	MainProbe.viewport(t).add_child(world)
	var handle: MatchHandle = await MatchBuilder.build(MatchBuilder.spec({
		"seed": SEED, "vehicles": ALL, "civilians": WALKERS,
		"defenders": { "count": 0 }, "invaders": { "count": 0 },
	}), world)
	var walkers := handle.crowd.civilians
	var vehicles := handle.vehicles()
	if not t.require(walkers.size() == WALKERS and vehicles.size() > 20,
			"premise: %d civilians among %d vehicles" % [walkers.size(), vehicles.size()]):
		return
	var parked := vehicles.map(func(v: Node2D) -> Vector2: return v.global_position)
	var seen := await _watch(t, walkers, vehicles)
	t.check(seen["beside"] > 5, "premise: their ways pass vehicles (%d did)" % seen["beside"])
	var held: Array = seen["walked"].filter(func(px: float) -> bool: return px < ALONG)
	t.check(held.size() <= HELD_UP,
			"the civilians get along (%d of %d walked under %d px)" % [held.size(), WALKERS, ALONG])
	var moved: Array = []
	for i in vehicles.size():
		if (vehicles[i] as Node2D).global_position.distance_to(parked[i]) > 1.0:
			moved.append(String(vehicles[i].name))
	t.expect_eq(moved, [], "and move no parked vehicle")
	world.get_parent().queue_free()
	await t.frames(3)


## `{ walked, beside }` after `WATCHED` s: how far each of `walkers` went, and how many came
## `BESIDE` one of `vehicles`.
func _watch(t: TestContext, walkers: Array, vehicles: Array) -> Dictionary:
	var last := walkers.map(func(c: Node2D) -> Vector2: return c.global_position)
	var walked := walkers.map(func(_c: Node2D) -> float: return 0.0)
	var beside := {}
	for step in int(WATCHED / STEP):
		await t.seconds(STEP)
		for i in walkers.size():
			var at: Vector2 = walkers[i].global_position
			walked[i] += at.distance_to(last[i])
			last[i] = at
			if vehicles.any(func(v: Node2D) -> bool: return Bays.gap(v, at) < BESIDE):
				beside[i] = true
	return { "walked": walked, "beside": beside.size() }
