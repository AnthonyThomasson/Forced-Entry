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
## The folder whose scripts hold the statics scanned.
const NAV_DIR := "res://scenes/navigation"
## The one static dictionary keyed by a nav map.
const INDEX := "NavState._owners"


func describe() -> Dictionary:
	return {
		"name": "A world's nav state ends with its world, in one teardown",
		"description": "No static dictionary keyed by a nav map but the owner index; freeing the "
			+ "NavWorld frees the steering, ring and avoid maps, forgets the memos, tells "
			+ "on_map_gone once and leaves the index; a second teardown does nothing.",
		"tags": ["navigation", "district", "avoid"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)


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
