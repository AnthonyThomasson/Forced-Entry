extends GameTest
## `NavBuilder.on_map_gone(map, callable)` (interface 9, issue #276): the hook for what is kept per
## map. It calls `callable` once, when the map's planning region leaves the tree, however often the
## region leaves after that; for a map with no planning region (the steering map) it answers false
## and never calls it.


func describe() -> Dictionary:
	return {
		"name": "A map's end is told once",
		"description": "on_map_gone calls back once when the planning region leaves the tree, and "
			+ "answers false for a map with no planning region.",
		"tags": ["navigation", "avoid"],
		"timeout": 8.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 400))
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var map := NavWorld.map_of(t.world)
	var region: NavigationRegion3D = t.world.find_children(
		"NavRegion", "NavigationRegion3D", true, false,
	)[0]
	var other := NavBuilder.steering_map(map)
	if not t.require(other.is_valid(), "premise: there is a map with no planning region"):
		return
	var calls := { "gone": 0, "other": 0 }
	t.check(
		not NavBuilder.on_map_gone(other, func() -> void: calls["other"] += 1),
		"a map with no planning region answers false",
	)
	t.check(
		NavBuilder.on_map_gone(map, func() -> void: calls["gone"] += 1),
		"the world's map answers true",
	)
	await t.frames(2)
	t.expect_eq(calls["gone"], 0, "nothing is called while the map stands")

	# The steering region goes first: its map goes with it, and it could not come back with
	# `region`.
	for steering in NavBuilder.steering_regions(region):
		steering.free()
	var parent := region.get_parent()
	parent.remove_child(region)
	t.expect_eq(calls["gone"], 1, "called as the planning region leaves the tree")
	t.check(
		not NavBuilder.on_map_gone(map, func() -> void: calls["other"] += 1),
		"and the map has no planning region left to hook",
	)
	parent.add_child(region)
	parent.remove_child(region)
	region.free()
	t.expect_eq(calls["gone"], 1, "and only once")
	t.expect_eq(calls["other"], 0, "a refused callable is never called")
