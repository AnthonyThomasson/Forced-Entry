extends GameTest
## #270, docs/civilians.md CV9: no way goes into the house. The only hiding spot lies past the
## house's floor: the civilian does not take the way through it.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(500, 420)
const GUNMAN := Vector2(120, 420)
## The spot, behind a wardrobe, and the "house" floor between, wider than any way round.
const BEHIND := Vector2(900, 420)
const HOUSE := Rect2(600, 0, 150, 840)


func describe() -> Dictionary:
	return {
		"name": "A civilian takes no way through the house",
		"description": "With its only hiding spot past the house's floor, a civilian "
			+ "never goes in.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1100, 840))
	s.object(&"cover", "wardrobe", Vector2(840, 420), { "rotated": true })
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(BEHIND)], HOUSE)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0, HOUSE)
	t.check(seen["ran"], "it runs")
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(not seen["entered"], "it never enters the house")
