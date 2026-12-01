extends GameTest
## The parking lot's low fence (#295, `lot_fence`): a solid, anchored kerb wall. A shove never
## moves it; its 3D twin stands where it does, low enough to see over (under a standing head,
## over the knee); the nav map is carved there, so a route goes round its end; and a walker
## heading straight at it is stopped short of the other side.

const Probe := preload("res://tests/_general/twin_probe.gd")
## The fence runs across x, between the two halves of the arena the walker would cross.
const FENCE_AT := Vector2(300, 200)
const FENCE_SIZE := Vector2(144, 10)
const FROM := Vector2(300, 100)
const TO := Vector2(300, 300)
## A low fence stands between these (px, 42.3 a metre: 0.4 m to 0.7 m).
const LOW := Vector2(17.0, 30.0)


func describe() -> Dictionary:
	return {
		"name": "A lot's low fence is solid, anchored, carved and stops a walker",
		"description": "A lot_fence piece is not moved by a shove, has a twin 17 to 30 px high, "
			+ "is a hole in the nav map (a route across it goes round) and stops a character "
			+ "walking straight at it.",
		"tags": ["furniture", "anchored", "navigation", "twins", "parking"],
		"timeout": 12.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 400))
	s.object(&"fence", "lot_fence", FENCE_AT)
	s.actor(&"walker", &"puppet", FROM)


func run(t: TestContext) -> void:
	await t.frames(3)
	var fence := t.object(&"fence")
	if not t.require(fence != null, "the fence is in the world"):
		return
	t.expect_eq(fence.get("size"), FENCE_SIZE, "the fence's footprint")
	var area := Rect2(FENCE_AT - FENCE_SIZE * 0.5, FENCE_SIZE)
	t.check(Probe.down(t, FENCE_AT).get("owner") == fence, "a ray dropped on it lands on its twin")
	var top := Probe.top_at(t, FENCE_AT)
	t.check(top >= LOW.x and top <= LOW.y, "it is a low fence: its top is %.1f px up" % top)
	Knockback.push(fence, Vector2(0, 3000))
	await t.frames(10)
	t.check(
		(fence as Node2D).global_position.distance_to(FENCE_AT) < 0.1,
		"a shove leaves it where it stands",
	)
	_carved(t, area)
	await _walker_stops(t, area)


## The nav map has no floor under the fence, and the way across goes round one of its ends.
func _carved(t: TestContext, area: Rect2) -> void:
	var map := NavWorld.map_of(t.world)
	if not t.require(NavBuilder.ready(map), "the nav map is baked"):
		return
	var off := NavBuilder.snap(map, FENCE_AT).distance_to(FENCE_AT)
	t.check(off >= FENCE_SIZE.y * 0.5, "no floor under the fence (%.1f px off it)" % off)
	var path := NavigationServer2D.map_get_path(map, FROM, TO, true)
	t.check(
		path.size() >= 2 and path[path.size() - 1].distance_to(TO) < 4.0,
		"there is a route to the far side",
	)
	var widest := 0.0
	for point in path:
		widest = maxf(widest, absf(point.x - FENCE_AT.x))
	t.check(
		widest >= area.size.x * 0.5,
		"the route goes round the fence's end (%.1f px out)" % widest,
	)


## A character walking straight at the far side stays on its own side of the fence.
func _walker_stops(t: TestContext, area: Rect2) -> void:
	var walker := t.actor(&"walker")
	t.puppet(&"walker").walk_to(TO)
	await t.seconds(3.0)
	t.check(
		walker.global_position.y > FROM.y + 30.0,
		"the walker set off toward it (at y %.1f)" % walker.global_position.y,
	)
	t.check(
		walker.global_position.y < area.position.y,
		"the walker is stopped short of the fence (at y %.1f)" % walker.global_position.y,
	)
