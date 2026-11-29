extends GameTest
## #270, docs/civilians.md CV11: two gunmen close on either side, firing by turns, do not turn a
## civilian back and forth where it stands.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(700, 420)
const EAST := Vector2(850, 420)
const WEST := Vector2(550, 420)


func describe() -> Dictionary:
	return {
		"name": "Two close gunmen do not pin a civilian",
		"description": "Gunmen close on either side of a civilian fire by turns: it gets away.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 840))
	s.actor(&"civ", &"civilian", START)
	s.actor(&"east", &"puppet", EAST, { "start_slot": 3 })
	s.actor(&"west", &"puppet", WEST, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var shots := 0
	var began := t.time
	# Shooting wide of it, northward.
	while t.time - began < 1.0:
		var who: StringName = &"east" if shots % 2 == 0 else &"west"
		var at := Vector2(EAST.x if shots % 2 == 0 else WEST.x, 0.0)
		if await Flight.shot(t, who, at) != Vector2.INF:
			shots += 1
	t.require(shots >= 6, "premise: both fire, by turns (%d shots)" % shots)
	t.check(
		civ.global_position.distance_to(START) >= 140.0,
		"it has got away: %s after %d shots" % [civ.position, shots],
	)
