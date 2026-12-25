extends GameTest
## #270, docs/civilians.md: a civilian shut in mid-side between two things that seal its sidewalk
## gets out round the nearer one, over the curb only so far as it must, and comes back onto the
## sidewalk; one that is not shut in never leaves it. Walked on grounds of the test's own, laid on
## an open stretch of a district's road.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Controller := preload("res://scenes/ai/civilian/civilian_controller.gd")
## The ring's half length along the road; its far side lies `DEEP` toward the block (-y).
const HALF := 130.0
const DEEP := 150.0
## The two seals' stretches along the side: the nearer to the middle first.
const NEAR := Vector2(-60.0, -40.0)
const FAR := Vector2(70.0, 90.0)
const SEEDS := [1, 2, 3, 4]


func describe() -> Dictionary:
	return {
		"name": "A civilian shut in between two seals gets out",
		"description": "Placed or walled in mid-side, a civilian steps round the nearer obstacle "
			+ "by the road's edge and returns to the sidewalk; one with a way never does.",
		"tags": ["ai", "civilian", "district", "walkway"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	_where_it_is_shut_in(t, at)
	await _from_the_middle(t, at)
	await _walled_in_as_it_walks(t, at)
	await _with_a_way(t, at)


## A ring whose side along the road is sealed over `stretches`: each from past the block side of
## the sidewalk to a little past what a civilian strays to.
func _ground(at: Transform2D, stretches: Array) -> CivilianGround:
	var ground := Ground.of(
		at,
		[Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(HALF, -DEEP), Vector2(-HALF, -DEEP)],
		[0, 0, 0, 0],
		[[0, 1], [1, 2], [2, 3], [3, 0]],
	)
	ground.solids.assign(stretches.map(
		func(x: Vector2) -> Rect2: return at * Rect2(x.x, -60, x.y - x.x, 105),
	))
	return ground


## What `MatchCivilians` places no one by.
func _where_it_is_shut_in(t: TestContext, at: Transform2D) -> void:
	var ground := _ground(at, [NEAR, FAR])
	t.check(Controller.shut_in(ground, at.origin), "shut in between the seals")
	t.check(Controller.shut_in(ground, at * Vector2(0, 55)), "and a little off the line there")
	t.check(not Controller.shut_in(ground, at * Vector2(-100, 0)), "not past a seal")
	t.check(not Controller.shut_in(_ground(at, [NEAR]), at.origin), "not with one seal only")


## Stood in the middle: out past the nearer seal, whatever it would draw.
func _from_the_middle(t: TestContext, at: Transform2D) -> void:
	for walk_seed: int in SEEDS:
		var civ := Ground.put(t, &"civ", _ground(at, [NEAR, FAR]), at.origin, walk_seed)
		var seen := { "out": 0.0, "far": 0.0 }
		var past := func() -> bool:
			var local := Ground.local(at, civ)
			seen["out"] = maxf(seen["out"], local.y)
			seen["far"] = maxf(seen["far"], local.x)
			return local.x < NEAR.x - 30.0 and absf(local.y) < CivilianTuning.stray
		t.check(await t.until(past, 10.0), "seed %d: past it and back on the sidewalk" % walk_seed)
		t.check(seen["far"] < 8.0, "seed %d: by the nearer seal (%.0f)" % [walk_seed, seen["far"]])
		t.check(
			seen["out"] > CivilianTuning.stray and seen["out"] < CivilianTuning.escape_out + 2.0,
			"seed %d: round by the road's edge (%.0f px out)" % [walk_seed, seen["out"]],
		)


## One already walking its side when it finds itself between the seals gets out the same way.
func _walled_in_as_it_walks(t: TestContext, at: Transform2D) -> void:
	var civ := Ground.put(t, &"civ", _ground(at, [NEAR, FAR]), at.origin, 2)
	t.controller(&"civ", &"head_for").head_for(0, 1)
	var seen := { "out": 0.0 }
	var past := func() -> bool:
		var local := Ground.local(at, civ)
		seen["out"] = maxf(seen["out"], local.y)
		return local.x < NEAR.x - 30.0 or local.x > FAR.y + 30.0
	t.check(await t.until(past, 12.0), "it gets out (at %s)" % Ground.local(at, civ))
	t.check(seen["out"] > CivilianTuning.stray, "round by the road's edge (%.0f)" % seen["out"])


## With one way open, even headed at the seal: it turns from it and keeps to the sidewalk.
func _with_a_way(t: TestContext, at: Transform2D) -> void:
	var civ := Ground.put(t, &"civ", _ground(at, [NEAR]), at.origin, 3)
	t.controller(&"civ", &"head_for").head_for(1, 0)
	var seen := { "out": 0.0 }
	var watch := func() -> bool:
		seen["out"] = maxf(seen["out"], Ground.local(at, civ).y)
		return false
	await t.until(watch, 15.0)
	t.check(seen["out"] <= CivilianTuning.stray + 1.0, "it never leaves it (%.0f)" % seen["out"])
