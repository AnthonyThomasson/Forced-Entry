extends GameTest
## `NavBuilder.avoid_route(map, { key, holes }, from, to)` (interface 9, issue #276): pending while
## the avoid map for the key is being baked, then `{ map, path, end_gap }`: the route round the
## holes and how far its end stops from the plain map's snap of `to`. A goal on open floor is
## reached; a goal in the middle of a carved box is left half the box and the agent's radius short;
## a goal under a chair is measured from the floor beside the chair the plain map snaps it to, not
## from the goal.

const ARENA := Rect2(0, 0, 800, 500)
const FROM := Vector2(100, 250)
const OPEN := Vector2(700, 250)
const CHAIR := Vector2(700, 100)
## A wall of floor across the middle, with 100 px open above and below.
const WALL := [Vector2(380, 100), Vector2(420, 100), Vector2(420, 400), Vector2(380, 400)]
## An 80 px box of floor round `BOXED`.
const BOXED := Vector2(560, 250)
const BOX := [Vector2(520, 210), Vector2(600, 210), Vector2(600, 290), Vector2(520, 290)]
## Half the box and the character's 14 px radius: how far short of `BOXED` a route stops, and the
## play the 4 px bake cells leave in it.
const SHORT := 54.0
const SLACK := 8.0


func describe() -> Dictionary:
	return {
		"name": "An avoid route pends while baking, then answers",
		"description": "avoid_route is pending until the avoid map lands, then gives the route "
			+ "round the holes and how far its end stops from the plain map's snap of the goal.",
		"tags": ["navigation", "bake", "avoid", "path"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(ARENA)
	s.switch(&"nav.rebake", false)
	s.object(&"chair", "chair", CHAIR)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var map := NavWorld.map_of(t.world)
	var wall := { "key": "wall", "holes": [PackedVector2Array(WALL)] }
	t.expect_eq(
		NavBuilder.avoid_route(NavBuilder.steering_map(map), wall, FROM, OPEN),
		{},
		"a map with no planning region (the steering map) answers nothing",
	)
	var started := NavBuilder.avoid_starts
	t.expect_eq(
		NavBuilder.avoid_route(map, wall, FROM, OPEN),
		{ "pending": true },
		"the first ask is pending",
	)
	await t.frames(1)
	t.expect_eq(
		NavBuilder.avoid_route(map, wall, FROM, OPEN),
		{ "pending": true },
		"and so is one while the bake is in flight",
	)
	var way: Dictionary = await _landed(t, map, wall, OPEN)
	if way.is_empty():
		return
	t.expect_eq(NavBuilder.avoid_starts - started, 1, "asking again baked nothing more")
	_check_round_the_wall(t, way)
	await _check_short_of_a_boxed_goal(t, map)
	_check_measured_from_the_snap(t, map, wall)


## The answer for `carve` once it is no longer pending, or {} when the test has ended.
func _landed(
	t: TestContext,
	map: RID,
	carve: Dictionary,
	to: Vector2,
) -> Dictionary:
	var ask := func() -> Dictionary:
		return NavBuilder.avoid_route(map, carve, FROM, to)
	if not t.require(
			await t.until(func(): return not ask.call().has("pending"), 8.0),
			"%s: the avoid map lands" % carve["key"],
	):
		return {}
	var way: Dictionary = ask.call()
	if not t.require(
			way.has("map") and way.has("path") and way.has("end_gap"),
			"%s: it answers a map, a path and an end gap (%s)" % [carve["key"], str(way.keys())],
	):
		return {}
	_check_gap_is_the_ends(t, map, way, to)
	return way


## `end_gap` is the distance from the path's last point to the plain map's snap of `to`.
func _check_gap_is_the_ends(t: TestContext, map: RID, way: Dictionary, to: Vector2) -> void:
	var path: PackedVector2Array = way["path"]
	t.expect_eq(
		way["end_gap"],
		path[-1].distance_to(NavBuilder.snap(map, to)),
		"the end gap is from the path's end to the snap of %s" % str(to),
	)


func _check_round_the_wall(t: TestContext, way: Dictionary) -> void:
	var path: PackedVector2Array = way["path"]
	t.check(way["map"] != NavWorld.map_of(t.world), "the map is not the world's")
	t.check(path[0].distance_to(FROM) < 2.0, "the path starts at `from`")
	t.check(
		Geometry2D.intersect_polyline_with_polygon(path, PackedVector2Array(WALL)).is_empty(),
		"no stretch of it is inside the hole",
	)
	t.check(path[-1].distance_to(OPEN) < 2.0, "and reaches the goal")
	t.check(way["end_gap"] < 2.0, "so there is no gap (%.1f px)" % way["end_gap"])


func _check_short_of_a_boxed_goal(t: TestContext, map: RID) -> void:
	var way: Dictionary = await _landed(
		t,
		map,
		{ "key": "box", "holes": [PackedVector2Array(BOX)] },
		BOXED,
	)
	if way.is_empty():
		return
	t.check(
		absf(way["end_gap"] - SHORT) <= SLACK,
		"a goal inside a hole is left %.0f px short (%.1f)" % [SHORT, way["end_gap"]],
	)


func _check_measured_from_the_snap(t: TestContext, map: RID, wall: Dictionary) -> void:
	var under := NavBuilder.snap(map, CHAIR).distance_to(CHAIR)
	if not t.require(under > 15.0, "premise: the goal is off the floor (%.1f px)" % under):
		return
	var way := NavBuilder.avoid_route(map, wall, FROM, CHAIR)
	_check_gap_is_the_ends(t, map, way, CHAIR)
	t.check(
		way["end_gap"] < 4.0,
		"the gap is from the floor the goal snaps to (%.1f px, goal %.1f off it)"
			% [way["end_gap"], under],
	)
