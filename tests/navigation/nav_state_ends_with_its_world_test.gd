extends GameTest
## A world's nav state lives and dies with its `NavWorld` (#305): the steering, ring and avoid maps,
## what each awaits and what was learned of them hang on `NavWorld.state`, and one idempotent
## teardown ends them, run by the planning region's exit or the NavWorld's own. The domain keeps no
## static dictionary keyed by a nav map but the weak index of which NavWorld owns a map
## (`NavState._owners`: instance ids, never state).

const SEED := 7
## How long (sim s) a map may take to answer: it is baked and taken in on the server's threads.
const WAIT := 12.0
## The radius (px) of the hole the avoid map is asked to carve.
const HOLE := 20.0
## `NavBuilder.avoid_idle_frames` for the test: an avoid map not asked for this long is swept.
const IDLE := 20
## Far from the first house, for a second nav on the same map.
const FAR := Vector2(3000, 0)
## The folder whose scripts hold the statics scanned.
const NAV_DIR := "res://scenes/navigation"
## The one static dictionary keyed by a nav map.
const INDEX := "NavState._owners"


func describe() -> Dictionary:
	return {
		"name": "A world's nav state ends with its world, in one teardown",
		"description": "No static dictionary keyed by a nav map but the owner index; freeing the "
			+ "NavWorld frees the steering, ring and avoid maps, forgets the memos, tells "
			+ "on_map_gone once and leaves the index; a second teardown does nothing; the idle "
			+ "sweep's avoid map leaves the index; the older of two navs on a map leaving first "
			+ "keeps the newer answering.",
		"tags": ["navigation", "district", "avoid"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)
	s.set_static(NavBuilder, "avoid_idle_frames", IDLE)


func run(t: TestContext) -> void:
	var map := NavWorld.map_of(t.world.house)
	var nav := NavWorld.on(map)
	if not t.require(nav != null, "premise: the district has a nav"):
		return
	var state := nav.state
	if not t.require(
		await t.until(func() -> bool: return nav.settled(), WAIT), "premise: the nav is settled"
	):
		return
	var rooms := WorldGen.get_rooms(t.world.house)
	var from := (rooms[0]["rect"] as Rect2).get_center()
	var to := (rooms[1]["rect"] as Rect2).get_center()
	await _check_idle_sweep(t, nav, from)
	var avoid := NavBuilder.avoid_map(nav.region, "ends", [NavBuilder.body_hole(from, HOLE)])
	NavBuilder.snap(map, from)
	NavBuilder.route(map, from, to)
	var calls := { "gone": 0 }
	NavBuilder.on_map_gone(map, func() -> void: calls["gone"] += 1)
	var owned := { "steering": state.steering, "ring": state.ring, "avoid": avoid }
	for kind: String in owned:
		var made: RID = owned[kind]
		if not t.require(made.is_valid(), "premise: the nav has a %s map" % kind):
			return
	_check_no_map_keyed_statics(t, map, owned)
	t.check(state.routes.holds(map), "premise: a route is remembered on the nav")

	nav.queue_free()
	await t.frames(2)
	await _check_ended(t, state, owned, map, calls["gone"])
	await _check_region_first(t)
	await _check_older_first(t)


## An avoid map the idle sweep frees (the next ask for another key, once `IDLE` frames have passed
## unasked) leaves the index and the server, and what the world learned of it goes; the world and
## its other avoid map stand.
func _check_idle_sweep(t: TestContext, nav: NavWorld, at: Vector2) -> void:
	var state := nav.state
	var hole := [NavBuilder.body_hole(at, HOLE)]
	var idle := NavBuilder.avoid_map(nav.region, "idle", hole)
	if not t.require(idle.is_valid(), "premise: an avoid map is made"):
		return
	t.check(NavState.of(idle) == state, "premise: the avoid map is in the index")
	if not t.require(
		await t.until(func() -> bool: return NavBuilder.ready(idle), WAIT),
		"premise: the avoid map answers",
	):
		return
	NavBuilder.snap(idle, at)
	NavBuilder.route(idle, at, at + Vector2(60, 0))
	t.check(state.snaps.holds(idle) and state.routes.holds(idle), "premise: it has memos")
	await t.frames(IDLE + 2)
	var kept := NavBuilder.avoid_map(nav.region, "kept", hole)
	await t.frames(2)
	t.check(NavState.of(idle) == null, "the swept avoid map has left the index")
	t.check(not state.avoid.has("idle"), "and the world's entry")
	t.check(
		await t.until(func() -> bool: return not NavigationServer3D.get_maps().has(idle), WAIT),
		"and the server's maps",
	)
	t.check(not state.snaps.holds(idle) and not state.routes.holds(idle), "and holds no memo of it")
	t.check(NavState.of(kept) == state, "the avoid map just asked for stands in the index")
	t.check(NavState.of(NavWorld.map_of(t.world.house)) == state, "and so does the world")


## The state of the freed nav keeps and tells nothing, a second teardown too.
func _check_ended(
	t: TestContext,
	state: NavState,
	owned: Dictionary,
	map: RID,
	told: int,
) -> void:
	t.expect_eq(told, 1, "the world's end is told once")
	for kind: String in owned:
		var made: RID = owned[kind]
		t.check(
			await t.until(func() -> bool: return not NavigationServer3D.get_maps().has(made), WAIT),
			"the %s map is freed" % kind,
		)
		t.check(not state.snaps.holds(made), "no snap of the %s map is kept" % kind)
		t.check(not state.routes.holds(made), "no route of the %s map is kept" % kind)
		t.check(NavState.of(made) == null, "the %s map has left the index" % kind)
	t.check(not state.routes.holds(map), "and no route of the planning map is kept")
	t.check(NavState.of(map) == null and NavWorld.on(map) == null, "the planning map too")
	t.check(state.avoid.is_empty(), "and no avoid entry is left")


## Freeing the planning region ends the state; the NavWorld leaving later does nothing more.
func _check_region_first(t: TestContext) -> void:
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.world.add_child(viewport)
	var world := Node2D.new()
	viewport.add_child(world)
	var house := WorldGen.generate(5, "", Vector2.ZERO, world)
	var nav := NavWorld.add(world, { "root": house, "rooms": WorldGen.get_rooms(house) })
	var map := NavWorld.map_of(world)
	var steering := nav.state.steering
	var calls := { "gone": 0 }
	NavBuilder.on_map_gone(map, func() -> void: calls["gone"] += 1)
	nav.region.free()
	t.expect_eq(calls["gone"], 1, "the region's exit tells the world's end")
	t.check(
		await t.until(func() -> bool: return not NavigationServer3D.get_maps().has(steering), WAIT),
		"and frees the steering map",
	)
	t.check(NavState.of(steering) == null and NavState.of(map) == null, "and leaves the index")
	nav.free()
	t.expect_eq(calls["gone"], 1, "the NavWorld leaving after it tells nothing more")
	viewport.queue_free()


## No static dictionary of the domain's scripts has a nav map for a key, but the owner index, which
## holds nothing but the ids of the NavWorlds that own a map. `owned` is the world's maps, `map` its
## planning map: the index must list each.
func _check_no_map_keyed_statics(t: TestContext, map: RID, owned: Dictionary) -> void:
	var seen := 0
	for file in DirAccess.get_files_at(NAV_DIR):
		if not file.ends_with(".gd"):
			continue
		var script := load("%s/%s" % [NAV_DIR, file]) as GDScript
		var source := FileAccess.get_file_as_string("%s/%s" % [NAV_DIR, file])
		for line in source.split("\n"):
			if not line.begins_with("static var "):
				continue
			var name := line.trim_prefix("static var ").split(":")[0].split(" ")[0]
			var value: Variant = script.get(name)
			if not value is Dictionary:
				continue
			seen += 1
			var label := "%s.%s" % [script.get_global_name(), name]
			if label == INDEX:
				_check_index(t, value, map, owned)
				continue
			for key: Variant in value:
				t.check(typeof(key) != TYPE_RID, "%s has no nav map for a key" % label)
	t.check(seen > 0, "premise: the scan found static dictionaries")


## The owner index lists every map of the world and nothing but instance ids.
func _check_index(t: TestContext, index: Dictionary, map: RID, owned: Dictionary) -> void:
	for made: RID in [map] + owned.values():
		t.check(index.has(made), "the index lists a map of the world")
	for key: RID in index:
		for id: Variant in index[key]:
			t.check(typeof(id) == TYPE_INT, "the index holds an instance id, nothing else")


## Two navs on one planning map: the older leaving first frees its own maps, drops its own memo and
## leaves the index, while the newer still owns the map, answers for it and keeps its maps and memo.
func _check_older_first(t: TestContext) -> void:
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.world.add_child(viewport)
	var world := Node2D.new()
	viewport.add_child(world)
	var older := _add(world, 5, Vector2.ZERO)
	var map := NavWorld.map_of(world)
	if not t.require(
		await t.until(func() -> bool: return older.settled(), WAIT), "premise: the older is settled"
	):
		viewport.queue_free()
		return
	_ask_a_route(map, older)
	var older_state := older.state
	t.check(older_state.routes.holds(map), "premise: the older learned a route of the map")
	var newer := _add(world, 6, FAR)
	t.check(NavWorld.on(map) == newer, "premise: the newer nav is the map's")
	if not t.require(
		await t.until(func() -> bool: return newer.settled(), WAIT),
		"premise: the newer nav is settled",
	):
		viewport.queue_free()
		return
	_ask_a_route(map, newer)
	var older_steering := older.state.steering
	var newer_steering := newer.state.steering
	older.free()
	t.check(not older_state.routes.holds(map), "the older's memo of the planning map is dropped")
	t.check(NavWorld.on(map) == newer, "the older leaving first leaves the newer the map's")
	t.check(NavState.of(map) == newer.state, "its state answers for the planning map")
	t.check(NavState.of(newer_steering) == newer.state, "and for its steering map")
	t.check(NavState.of(older_steering) == null, "the older's steering map has left the index")
	t.check(
		await t.until(
			func() -> bool: return not NavigationServer3D.get_maps().has(older_steering), WAIT),
		"and is freed",
	)
	t.check(NavigationServer3D.get_maps().has(newer_steering), "the newer's steering map stands")
	t.check(newer.state.routes.holds(map), "the newer keeps what it learned of the planning map")
	t.check(NavBuilder.ready(map), "the planning map still answers, for the newer")
	viewport.queue_free()


## A route inside `nav`'s first room, asked of the planning `map`.
func _ask_a_route(map: RID, nav: NavWorld) -> void:
	var from: Vector2 = (nav.site.rooms[0]["rect"] as Rect2).get_center()
	NavBuilder.route(map, from, from + Vector2(60, 0))


func _add(world: Node2D, house_seed: int, entrance: Vector2) -> NavWorld:
	var house := WorldGen.generate(house_seed, "", entrance, world)
	return NavWorld.add(world, { "root": house, "rooms": WorldGen.get_rooms(house) })
