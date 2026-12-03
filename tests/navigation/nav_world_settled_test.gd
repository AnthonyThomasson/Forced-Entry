extends GameTest
## Interface 9: `NavWorld`, one world's nav, and its one ready rule, `settled()`. `add` bakes in the
## call, but a map takes a region in a frame or more later, so the nav is not settled when `add`
## returns; `start()` waits until it is and starts the re-baker's ticks. A second nav in the same
## world is the map's (`NavWorld.on`: the last one wins, until it leaves and the earlier one answers
## again; each keeps its own steering map and state) and the map is unsettled again until it has
## taken the new house in. A nav whose planning map answers and whose steering map does not is not
## settled. `start(false)` waits for nothing, and a world freed while `start` waits still hands its
## caller back. Each house is built in a world of its own (`MainProbe.viewport`), as a match's is.

const MainProbe := preload("res://tests/_main/main_probe.gd")
## Far from the first house: nothing of the first mesh is near the second.
const FAR := Vector2(3000, 0)
## How far (px) a room's centre may lie from the floor a settled map snaps it to (a centre under a
## piece of furniture).
const NEAR := 200.0


func describe() -> Dictionary:
	return {
		"name": "A world's nav is settled only once its maps answer with it",
		"description": "Not settled when add returns; settled once start returns, with the ticks "
			+ "running; the last nav on a map is the map's; start(false) does not wait; a world "
			+ "freed during the wait hands the caller back.",
		"tags": ["navigation", "bake", "setup"],
		"timeout": 20.0,
	}


func run(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	await _check_start(t, world)
	await _check_second(t, world)
	await _check_steering_lags(t)
	await _check_freed(t)


## `add`, then `start`.
func _check_start(t: TestContext, world: Node2D) -> void:
	var nav := _add(world, 5, Vector2.ZERO)
	var map := NavWorld.map_of(world)
	t.check(NavWorld.on(map) == nav, "the nav is the map's")
	t.check(not nav.settled(), "not settled as add returns")
	t.check(nav.updater.timer.is_stopped(), "and nothing ticks yet")
	await nav.start()
	t.check(nav.settled(), "settled once start returns")
	t.check(not nav.updater.timer.is_stopped(), "with the re-baker's ticks running")
	var steering := NavBuilder.steering_map(map)
	t.check(steering.is_valid() and NavBuilder.ready(steering), "the steering map answers too")


## A second house into the same world, started without a wait, then taken out again.
func _check_second(t: TestContext, world: Node2D) -> void:
	var first := NavWorld.on(NavWorld.map_of(world))
	var first_steering := first.state.steering
	var nav := _add(world, 6, FAR)
	var map := NavWorld.map_of(world)
	t.check(NavWorld.on(map) == nav, "the second nav on the map is the map's")
	var second_steering := nav.state.steering
	t.check(
		second_steering.is_valid() and second_steering != first_steering,
		"each nav keeps a steering map of its own",
	)
	t.expect_eq(
		NavBuilder.steering_map(map), second_steering, "and the map's query goes to the last nav")
	t.check(not nav.settled(), "not settled while the map shows only the first house")
	var returned := { "done": false }
	var start := func() -> void:
		await nav.start(false)
		returned["done"] = true
	start.call()
	t.check(returned["done"], "start(false) returns in the call")
	t.check(not nav.updater.timer.is_stopped(), "with the ticks running")
	t.check(
		await t.until(func() -> bool: return nav.settled(), 5.0),
		"settled once the map has taken the second house in",
	)
	var centre: Vector2 = (nav.site.rooms[0]["rect"] as Rect2).get_center()
	t.check(
		NavBuilder.snap(map, centre).distance_to(centre) < NEAR,
		"and a snap at the second house lands on it",
	)
	nav.queue_free()
	await t.frames(2)
	t.check(NavWorld.on(map) == first, "the first is the map's again once the second has left")
	t.expect_eq(
		NavBuilder.steering_map(map), first_steering, "and so is its steering map")
	t.check(
		not NavigationServer3D.get_maps().has(second_steering)
		and NavigationServer3D.get_maps().has(first_steering),
		"only the second nav's steering map was freed with it",
	)
	t.check(NavBuilder.ready(map), "the map answers, for the first nav's state")


## The planning map answers while the steering map does not: it is held back on the server, as a
## map is that has not synchronized yet.
func _check_steering_lags(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	var nav := _add(world, 5, Vector2.ZERO)
	var map := NavWorld.map_of(world)
	var steering := NavBuilder.steering_map(map)
	NavigationServer3D.map_set_active(steering, false)
	if not t.require(
		await t.until(func() -> bool: return NavBuilder.ready(map), 5.0),
		"premise: the planning map answers",
	):
		return
	t.check(not nav.settled(), "not settled while the steering map does not answer")
	NavigationServer3D.map_set_active(steering, true)
	t.check(
		await t.until(func() -> bool: return nav.settled(), 5.0),
		"settled once it does",
	)


## A world freed while `start` waits.
func _check_freed(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	var nav := _add(world, 5, Vector2.ZERO)
	var returned := { "done": false }
	var start := func() -> void:
		await nav.start()
		returned["done"] = true
	start.call()
	if not t.require(not returned["done"], "premise: start waits for the maps"):
		return
	world.queue_free()
	t.check(
		await t.until(func() -> bool: return returned["done"], 8.0),
		"the caller is handed back when the world goes during the wait",
	)


## The nav of a generated house `house_seed` at `entrance`, under `world`.
func _add(world: Node2D, house_seed: int, entrance: Vector2) -> NavWorld:
	var house := WorldGen.generate(house_seed, "", entrance, world)
	return NavWorld.add(world, { "root": house, "rooms": WorldGen.get_rooms(house) })
