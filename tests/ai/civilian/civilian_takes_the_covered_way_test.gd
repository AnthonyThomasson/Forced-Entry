extends GameTest
## #270, docs/civilians.md CV9: of two hiding spots about as far off, a civilian takes the one
## whose way crosses less of the shooter's line of fire.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
## The civilian, the gunman west of it, and a spot north and one (a little nearer) south of it. A
## wardrobe covers most of the way north; on the way south the one wardrobe covers only the spot.
const START := Vector2(500, 420)
const GUNMAN := Vector2(120, 420)
const NORTH := Vector2(500, 170)
const SOUTH := Vector2(500, 660)


func describe() -> Dictionary:
	return {
		"name": "A civilian takes the covered way",
		"description": "Of a covered way north and a shorter-by-a-little open way south, "
			+ "a civilian runs north.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 840))
	for y: float in [235.0, 325.0, 618.0]:
		s.object(StringName("cover%d" % int(y)), "wardrobe", Vector2(430, y), { "rotated": true })
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(SOUTH), Flight.spot_room(NORTH)])
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	t.require(Flight.seen_from(civ, source), "premise: the gunman sees the civilian")
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0)
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(
		civ.global_position.distance_to(NORTH) < 20.0,
		"at the spot with the covered way: %s" % civ.global_position.round(),
	)
