extends GameTest
## #270: a civilian standing in the way holds no NPC up. Civilians are no holes in the steering map,
## so a walk cannot be told a way round one there; an NPC walks on past it, shouldering it aside,
## rather than waiting short of it. A defender sent to search a corridor (scripted Von) has a
## civilian standing in it on the way.

const WEST := Rect2(0, 0, 400, 600)
const CORRIDOR := Rect2(400, 0, 100, 600)
const NORTH_DOOR := Vector2(400, 100)
const START := Vector2(100, 100)
const CIV := Vector2(450, 220)


func describe() -> Dictionary:
	return {
		"name": "A civilian standing in the way holds no NPC up",
		"description": "A defender searching a corridor with a civilian standing in it gets past "
			+ "the civilian promptly.",
		"tags": ["ai", "civilian", "navigation", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.layout([
		{ "key": "west", "type": "living_room", "rect": WEST },
		{ "key": "corridor", "type": "hallway", "rect": CORRIDOR },
	], [{ "pos": NORTH_DOOR, "width": 70.0 }])
	s.switch(&"nav.rebake", true)
	s.von_script([{ "pick": "search" }, { "pick": "room_corridor" }])
	s.actor(&"walker", &"defender", START)
	s.actor(&"civ", &"civilian", CIV)


func run(t: TestContext) -> void:
	var walker := t.actor(&"walker")
	var brain := t.controller(&"walker", &"current_act")
	var st := { "dest": Vector2.INF }
	var past := func() -> bool:
		var point = brain.debug_state().get("params", {}).get("point", null)
		if st["dest"] == Vector2.INF and point is Array and point.size() == 2:
			st["dest"] = Vector2(point[0], point[1])
		var at: Vector2 = walker.global_position
		return CORRIDOR.has_point(at) and at.y > CIV.y + 60.0
	var got_past: bool = await t.until(past, 12.0)
	if not t.require(
			(st["dest"] as Vector2) != Vector2.INF and (st["dest"] as Vector2).y > CIV.y + 40.0,
			"premise: the walk's destination (%s) lies past the civilian" % st["dest"],
	):
		return
	t.check(got_past, "the walker got past the civilian (it stands at %s)" % walker.global_position)
