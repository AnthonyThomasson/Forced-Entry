extends GameTest
## `NavBuilder.body_hole(pos, radius)` (interface 9, issue #276): the ring a body is carved out of
## an avoid map as, ten corners `radius` px round it, the first on +x and each 36 degrees on. Carved
## into an avoid route across it, the route goes round the body instead of through it.

const ARENA := Rect2(0, 0, 800, 500)
const BODY := Vector2(400, 250)
const RADIUS := 20.0
## The ten corners of a 20 px ring round `BODY`, worked from cos and sin of 0, 36, 72, ... degrees.
const RING := [
	Vector2(420.0, 250.0),
	Vector2(416.180, 261.756),
	Vector2(406.180, 269.021),
	Vector2(393.820, 269.021),
	Vector2(383.820, 261.756),
	Vector2(380.0, 250.0),
	Vector2(383.820, 238.244),
	Vector2(393.820, 230.979),
	Vector2(406.180, 230.979),
	Vector2(416.180, 238.244),
]
const FROM := Vector2(100, 250)
const TO := Vector2(700, 250)


func describe() -> Dictionary:
	return {
		"name": "A body is carved as a ten-sided ring",
		"description": "body_hole gives ten corners the radius round the body, and an avoid "
			+ "route carved with it goes round the body.",
		"tags": ["navigation", "bake", "avoid"],
		"timeout": 12.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(ARENA)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var hole := NavBuilder.body_hole(BODY, RADIUS)
	if not t.require(hole.size() == RING.size(), "ten corners (%d)" % hole.size()):
		return
	for i in RING.size():
		t.check(
			hole[i].distance_to(RING[i]) < 0.01,
			"corner %d is at %s (%s)" % [i, str(RING[i]), str(hole[i])],
		)
	var map := NavWorld.map_of(t.world)
	var ask := func() -> Dictionary:
		return NavBuilder.avoid_route(map, { "key": "body", "holes": [hole] }, FROM, TO)
	if not t.require(
			await t.until(func(): return ask.call().has("path"), 8.0),
			"the avoid route is answered",
	):
		return
	var path: PackedVector2Array = ask.call()["path"]
	var nearest := INF
	for i in range(1, path.size()):
		var closest := Geometry2D.get_closest_point_to_segment(BODY, path[i - 1], path[i])
		nearest = minf(nearest, closest.distance_to(BODY))
	t.check(
		nearest > RADIUS,
		"the route stays clear of the body (%.1f px from its centre)" % nearest,
	)
