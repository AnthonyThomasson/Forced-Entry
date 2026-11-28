extends GameTest
## #270: a civilian standing still is no hole in the steering map, which a character at rest
## otherwise is, so 20 of them never re-bake the district's steering tiles. A civilian and a puppet
## both stand: the puppet alone is carved, and a path past the civilian runs straight.

const CIV := Vector2(300, 100)
const PUPPET := Vector2(300, 220)


func describe() -> Dictionary:
	return {
		"name": "A civilian at rest is no hole in the steering map",
		"description": "A standing civilian and a standing puppet: only the puppet is a hole, and "
			+ "the steering path past the civilian runs straight through it.",
		"tags": ["navigation", "bake", "character", "civilian"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 300))
	s.switch(&"nav.rebake", true)
	s.actor(&"civ", &"civilian", CIV)
	s.actor(&"puppet", &"puppet", PUPPET)


func run(t: TestContext) -> void:
	var carved := func() -> bool: return _clearance(t, PUPPET) > 20.0
	if not t.require(await t.until(carved, 5.0), "premise: the standing puppet is carved"):
		return
	t.expect_eq(NavBuilder.character_holes(t.world).size(), 1, "only the puppet is a hole")
	t.check(_clearance(t, CIV) < 2.0, "the steering path runs through where the civilian stands")


## How far the steering path along the row of `at` keeps from it.
func _clearance(t: TestContext, at: Vector2) -> float:
	var map := NavBuilder.steering_map(NavWorld.map_of(t.world))
	var path := NavPlan.path(map, Vector2(60, at.y), Vector2(540, at.y), true)
	var least := INF
	for i in range(1, path.size()):
		var near := Geometry2D.get_closest_point_to_segment(at, path[i - 1], path[i])
		least = minf(least, near.distance_to(at))
	return least
