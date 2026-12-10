extends GameTest
## #296, docs/civilians.md CV4: civilians who meet head on in a gap one body wide, a third queued
## behind one of them, do not stand there: one gives way, those behind it back out, and the gap
## clears both ways.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The gap, in the road's frame: what is solid leaves a body's centre 14 px of room (y 24 to 38)
## for 59 px either side of the middle (the solid and the lane's 9 px off it); open road elsewhere.
const SOLID := Rect2(-50, -60, 100, 75)
## Past this (px along) a civilian is out of the gap and clear of its mouth.
const CLEAR_OF := 75.0
const SECONDS := 15.0
## None of the three stays within `SPOT` px of one spot longer than this (s): a first stand of up
## to 1 s, about a second to give way, and the time those queued behind take to back out.
const STANDS := 5.0
const SPOT := 30.0
const SEEDS := { &"first": 3, &"behind": 4, &"against": 5 }


func describe() -> Dictionary:
	return {
		"name": "Civilians head on in a gap one body wide get apart",
		"description": "Two walk one way through a gap one body wide and one the other: none "
			+ "stands for long, and walkers get through it both ways.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.set_static(CivilianTuning, &"pause_chance", 0.0)
	s.actor(&"first", &"civilian", Vector2(0, 200))
	s.actor(&"behind", &"civilian", Vector2(40, 200))
	s.actor(&"against", &"civilian", Vector2(80, 200))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	var ground := Ground.of(at, [Vector2(-140, 0), Vector2(140, 0)], [0, 0], [[0, 1]])
	ground.solids.assign([at * SOLID])
	var starts := {
		&"first": [Vector2(-70, 17), 0], &"behind": [Vector2(-115, 17), 0],
		&"against": [Vector2(70, 24), 1],
	}
	var walkers: Array = []
	for id: StringName in starts:
		var civ := Ground.put(t, id, ground, at * (starts[id][0] as Vector2), SEEDS[id])
		var from: int = starts[id][1]
		t.controller(id, &"head_for").head_for(from, 1 - from)
		walkers.append({ "civ": civ, "spot": civ.global_position, "since": t.time, "most": 0.0,
				"side": signf(Ground.local(at, civ).x), "through": {} })
	await _watch(t, at, walkers)
	for w: Dictionary in walkers:
		t.check(
			w["most"] <= STANDS,
			"%s stood %.1f s about one spot at the most" % [w["civ"].name, w["most"]],
		)
	for way: float in [1.0, -1.0]:
		t.check(
			walkers.any(func(w: Dictionary) -> bool: return w["through"].has(way)),
			"someone got through the gap toward %+.0f" % way,
		)


## Watch the three for `SECONDS`: the longest each stays about one spot, and the ways it goes
## through the gap (out one side after being out the other).
func _watch(t: TestContext, at: Transform2D, walkers: Array) -> void:
	var until: float = t.time + SECONDS
	while t.time < until:
		await t.frames(6)
		for w: Dictionary in walkers:
			var civ: Node2D = w["civ"]
			if civ.global_position.distance_to(w["spot"]) > SPOT:
				w["spot"] = civ.global_position
				w["since"] = t.time
			w["most"] = maxf(w["most"], t.time - float(w["since"]))
			var x := Ground.local(at, civ).x
			if absf(x) > CLEAR_OF:
				if signf(x) != w["side"]:
					w["through"][signf(x)] = true
				w["side"] = signf(x)
