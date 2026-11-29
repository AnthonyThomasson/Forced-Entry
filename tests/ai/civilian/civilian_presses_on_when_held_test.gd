extends GameTest
## #270, docs/civilians.md: a civilian held about one spot too long, with people both before and
## behind it that turning round cannot get it past, walks on regardless.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The hold (s) the test allows, short of the game's.
const HELD := 8.0


func describe() -> Dictionary:
	return {
		"name": "A civilian held too long walks on regardless",
		"description": "Shut between two people on a way one body wide, a civilian waits and "
			+ "turns, then presses through.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))
	s.actor(&"before", &"puppet", Vector2(0, 260))
	s.actor(&"after", &"puppet", Vector2(0, 320))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	var ground := Ground.of(at, [Vector2(-130, 0), Vector2(130, 0)], [0, 0], [[0, 1]])
	ground["solids"] = [at * Rect2(-140, -60, 280, 62), at * Rect2(-140, 32, 280, 40)]
	t.actor(&"before").global_position = at * Vector2(34, 17)
	t.actor(&"after").global_position = at * Vector2(-34, 17)
	var was: float = CivilianTuning.hold_cap
	CivilianTuning.hold_cap = HELD
	await _shut_between(t, at, ground)
	CivilianTuning.hold_cap = was


func _shut_between(t: TestContext, at: Transform2D, ground: Dictionary) -> void:
	var civ := Ground.put(t, &"civ", ground, at * Vector2(0, 17), 3)
	t.controller(&"civ", &"head_for").head_for(0, 1)
	var moved := func() -> bool: return absf(Ground.local(at, civ).x) > 30.0
	var early: bool = await t.until(moved, HELD - 1.0)
	t.check(not early, "premise: it is held (at %s)" % Ground.local(at, civ))
	t.check(await t.until(moved, 8.0), "it walks on (at %s)" % Ground.local(at, civ))
