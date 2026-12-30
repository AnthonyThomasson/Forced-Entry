extends RefCounted
## Testing helper (ticket #344, not a test): a hand-written checkpoint record in an arena, and the
## places in it. World Generation makes the real records (`DistrictReads.get_checkpoints`); this one
## keeps their names and meanings, with numbers of its own. The opening is the whole arena: its side
## walls are the opening's wall faces.
## `const Maps := preload("res://tests/_objects/checkpoint_maps.gd")`.

## The own frame: origin on the outer street's edge at the middle of the driving lanes, -y out of
## the district, x to the right looking out.
const HALF := 150.0
const LEFT := -230.0
const RIGHT := 270.0
const SIDE := 1
const ARM_Y := -290.0
const MOUTH_Y := -600.0
const END_Y := -760.0
const LINE_Y := -250.0
const BOOTH := Rect2(170, -345, 44, 80)
const GATE := { "from": 214.0, "to": 258.0, "y": -300.0 }
## Where the own frame's origin stands in the world, and how far into the city the arena runs.
const ORIGIN := Vector2(500, 900)
const CITY := 1000.0
const WALL := 12.0


## The own-frame-to-world transform: `turns` quarter turns, clockwise on screen, about the origin.
static func frame(turns := 0) -> Transform2D:
	return Transform2D(turns * PI * 0.5, ORIGIN)


## The world point of own-frame (x, y).
static func at(x: float, y: float, turns := 0) -> Vector2:
	return frame(turns) * Vector2(x, y)


## The world direction of the own-frame direction (x, y); (0, -1) is out of the district.
static func dir(x: float, y: float, turns := 0) -> Vector2:
	return Vector2(x, y).rotated(turns * PI * 0.5)


## The checkpoint record, `turns` quarter turns round.
static func record(turns := 0) -> Dictionary:
	return {
		"place": 1, "road": 1, "outward": dir(0, -1, turns), "frame": frame(turns),
		"half": HALF, "left": LEFT, "right": RIGHT, "side": SIDE,
		"arm_y": ARM_Y, "mouth_y": MOUTH_Y, "end_y": END_Y, "line_y": LINE_Y,
		"booth": BOOTH, "gate": GATE.duplicate(),
		"points": {},
	}


## An arena whose side walls' faces are the opening's, `turns` quarter turns round; it runs from the
## end of the tunnel to `CITY` px into the city.
static func arena(s: TestSetup, turns := 0) -> void:
	var own := Rect2(LEFT - WALL * 0.5, END_Y, RIGHT - LEFT + WALL, CITY - END_Y)
	var a := frame(turns) * own.position
	var b := frame(turns) * own.end
	s.arena(Rect2(a.min(b), (a - b).abs()), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)


## Who holds seat `seat_id` of `car` (null when nobody).
static func holder(car: Node, seat_id: StringName) -> Node:
	for seat: Dictionary in car.seats():
		if seat["id"] == seat_id:
			return seat["occupant"]
	return null


## Build the checkpoint of `record(turns)` in the world of `t`, and let the twin space twin it.
static func spawn(t: TestContext, turns := 0) -> Checkpoint:
	var checkpoint := CheckpointFactory.spawn(record(turns), t.world.house)
	await t.frames(3)
	return checkpoint
