extends GameTest
## #270: a civilian's footsteps lead nobody anywhere. A defender stands in a closed room; on the
## far side of its wall a civilian (a puppet of the civilians' faction, so it can be walked) paces
## well within walking earshot, and the defender hears nothing of it; then a stranger paces the
## same lane, and its steps the defender does hear. Scripted Von; the defender is held still.

const LISTENER := Vector2(250, 400)
const LANE_X := 420.0
const HALF := 60.0
## How long (sim s) each walker paces the lane.
const PACE_TIME := 4.0


func describe() -> Dictionary:
	return {
		"name": "A civilian's footsteps are no hearing lead",
		"description": "A defender hears a stranger pacing behind its wall, never a civilian "
			+ "pacing the same lane.",
		"tags": ["ai", "civilian", "perception", "hearing", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.layout([
		{ "key": "den", "type": "living_room", "rect": Rect2(0, 0, 300, 800) },
		{ "key": "hall", "type": "hallway", "rect": Rect2(300, 0, 500, 800) },
	])
	s.von_script([{ "pick": "stay" }])
	s.actor(&"listener", &"defender", LISTENER, { "movement:speed": 0.0, "facing": Vector2.LEFT })
	s.actor(
		&"civ", &"puppet", Vector2(LANE_X, LISTENER.y - HALF), { "faction": &"civilian" }
	)
	s.actor(
		&"stranger", &"puppet", Vector2(LANE_X + 60.0, LISTENER.y - HALF), { "faction": &"invader" }
	)


func run(t: TestContext) -> void:
	var brain := t.controller(&"listener", &"debug_memory")
	if not await _pace(t, &"civ", LANE_X):
		return
	t.check(
		brain.debug_memory().get("footsteps", []).is_empty(),
		"the defender heard nothing of the civilian's steps",
	)
	if not await _pace(t, &"stranger", LANE_X + 60.0):
		return
	t.check(
		not brain.debug_memory().get("footsteps", []).is_empty(),
		"the stranger pacing the next lane it heard",
	)


## Actor `id` paces up and down the lane at `x`; false when it made no footfalls (set-up).
func _pace(t: TestContext, id: StringName, x: float) -> bool:
	var who := t.puppet(id)
	var walker := t.actor(id)
	var steps := { "count": 0 }
	var from := t.events.size()
	var ends := [Vector2(x, LISTENER.y + HALF), Vector2(x, LISTENER.y - HALF)]
	var leg := 0
	var end_at := t.time + PACE_TIME
	who.walk_to(ends[0])
	while t.time < end_at:
		if who.has_arrived():
			leg = (leg + 1) % 2
			who.walk_to(ends[leg])
		await t.frames(1)
	who.stop()
	await t.seconds(0.3)
	for e: Dictionary in t.events.slice(from):
		if e["topic"] == &"footfall" and e["data"].get("character") == walker:
			steps["count"] += 1
	return t.require(steps["count"] >= 4, "set-up: %s paced (%d footfalls)" % [id, steps["count"]])
