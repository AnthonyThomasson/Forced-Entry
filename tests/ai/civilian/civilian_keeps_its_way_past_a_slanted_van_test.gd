extends GameTest
## #346, docs/civilians.md CV17: a van that carries a walker past the end of its side is walked
## round on to the next one, however far from that side's start the walker comes past it: it keeps
## the side it chose.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
## Slanted across the line walked, short of the corner: the way past it ends far out in the road.
const SLANTED := Vector2(0, 0)
## Walk seeds whose next draw, were the walker to drop its side, would take it back to the van.
const SEEDS: Array[int] = [1, 4, 6]


func describe() -> Dictionary:
	return {
		"name": "A civilian keeps its way past a slanted van",
		"description": "Round a van that carries it past the corner, the walker goes on up the "
			+ "next side it chose.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 150.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"van", &"van", Vector2(-3000, -2600))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await Cars.park(t, at, &"van", SLANTED, -PI / 4.0)
	await t.seconds(1.5)
	for walk_seed in SEEDS:
		var civ := Ground.put(t, &"civ", Cars.ring(at), at * Vector2(-125, 17), walk_seed)
		t.controller(&"civ", &"head_for").head_for(0, 1)
		# How far it has come back down the next side, from the highest it got on it.
		var best := [INF, 0.0]
		var up := func(p: Vector2) -> bool:
			if p.x > 100.0:
				best[0] = minf(best[0], p.y)
				best[1] = maxf(best[1], p.y - best[0])
			return p.y < -100.0 and p.x > 60.0
		var seen: Dictionary = await Cars.watch(t, at, civ, up, 30.0)
		var what := "seed %d" % walk_seed
		t.check(seen["done"], "%s: up the next side (at %s)" % [what, Ground.local(at, civ)])
		t.check(best[1] < 20.0, "%s: without coming back (%.0f)" % [what, best[1]])
