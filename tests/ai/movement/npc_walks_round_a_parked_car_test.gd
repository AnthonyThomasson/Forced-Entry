extends GameTest
## Issue #346 rule 6: NPCs walk round a parked vehicle. A defender advancing on a far hostile has
## a car parked across its lane, and an invader in the next room a van: each goes round, without
## stalling against it or shoving it.

const Walk := preload("res://tests/_ai/npc_round_probe.gd")
## How far along (px) an NPC is once it is past the vehicle in its lane.
const PAST_X := 950.0
const CAR_AT := Vector2(700, 250)
const VAN_AT := Vector2(700, 750)


func describe() -> Dictionary:
	return {
		"name": "NPCs walk round a parked car",
		"description": "A defender and an invader advance on far hostiles with a car and a van "
			+ "parked across their lanes. Both go round without a stall or a shove.",
		"tags": ["ai", "navigation", "vehicle", "scripted"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	# Two halls with no way between, so each pair sees only itself.
	s.layout([
		{ "key": "north", "type": "living_room", "rect": Rect2(0, 0, 1600, 500) },
		{ "key": "south", "type": "kitchen", "rect": Rect2(0, 500, 1600, 500) },
	])
	s.von_script([{ "pick": "combat" }, { "pick": "advance" }])
	s.switch(&"nav.rebake", true)
	s.switch(&"ai.callouts", false)
	s.vehicle(&"car", &"car", CAR_AT, PI / 2.0)
	s.vehicle(&"van", &"van", VAN_AT, PI / 2.0)
	s.actor(&"defender", &"defender", Vector2(150, CAR_AT.y))
	s.actor(&"invader", &"invader", Vector2(150, VAN_AT.y))
	s.actor(
		&"burglar",
		&"puppet",
		Vector2(1500, CAR_AT.y),
		{ "faction": &"invader", "health:maximum": 1.0e6 },
	)
	s.actor(
		&"resident",
		&"puppet",
		Vector2(1500, VAN_AT.y),
		{ "faction": &"household", "health:maximum": 1.0e6 },
	)


func run(t: TestContext) -> void:
	var walks := [
		Walk.new(t, &"defender", &"car", PAST_X),
		Walk.new(t, &"invader", &"van", PAST_X),
	]
	var start := t.time
	while t.time - start < 30.0 and walks.any(func(w: Walk) -> bool: return not w.past()):
		await t.frames(1)
		for walk: Walk in walks:
			walk.sample()
	for walk: Walk in walks:
		walk.check(t)
