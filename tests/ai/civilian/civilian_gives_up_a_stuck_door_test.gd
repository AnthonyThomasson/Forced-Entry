extends GameTest
## #270, docs/civilians.md CV10: a door that will not open is given up on: the civilian does not
## stand at it for good.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const HALL := Rect2(0, 0, 600, 600)
const CLOSET := Rect2(600, 200, 200, 200)
const START := Vector2(450, 300)
const GUNMAN := Vector2(120, 500)
const DOORWAY := Vector2(600, 300)


func describe() -> Dictionary:
	return {
		"name": "A civilian gives up a door that will not open",
		"description": "Its hiding place is behind a door that barely moves: a civilian "
			+ "gives it up and hides elsewhere.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.layout([
		{ "key": "hall", "type": "hallway", "rect": HALL },
		{ "key": "closet", "type": "bedroom", "rect": CLOSET },
	], [
		{
			"pos": DOORWAY, "width": 60.0,
			"door": {
				"name": "door", "material": "hollow", "style": "flush",
				"hinge": DOORWAY + Vector2(0, -24), "swing_into": Vector2.RIGHT,
			},
		},
	])
	# A swing this slow is a door that will not open.
	s.set_static(DoorConfig, &"swing_time", 1000.0)
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [CLOSET])
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var door := t.object(&"door")
	var tried := func() -> bool: return door.angle() > 0.0
	if not t.require(await t.until(tried, 10.0), "premise: it tries the door (%s)" % civ.position):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0, CLOSET)
	t.check(seen["hidden"], "it gives up and crouches (at %s)" % civ.global_position.round())
	t.check(not seen["entered"], "without getting in")
	t.check(door.open_amount() < 0.5, "the door never opened")
