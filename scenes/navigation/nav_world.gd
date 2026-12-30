class_name NavWorld extends Node2D
## Navigation domain: one world's nav, and which navigation map a sim node stands on.
##
## As a node (`add`), it holds the site the maps are baked from and owns them: the planning region
## (with its steering regions, and a district's planning ring), the "Navigation holes" overlay and
## the re-baker, its children in that order. `start` waits for the maps and starts the re-baker's
## ticks, `settled` is the one ready rule, and `on` finds a map's.
##
## The static `map_of` / `map_in` say which map a node stands on (D4,
## `docs/adr/0016-the-nav-mesh-is-baked-by-the-3d-baker-from-projected-plan-footprints.md`). The nav
## is 3D: every region and agent is on the navigation map of the 3D world of the node's twin space
## (`TwinWorlds.world_in`, interface 29), the map of the sim's own viewport where no twin space
## stands beside it (a world built by hand), which a bare `World2D` has no map of.

## Draw-only overlay for the holes the bakes carve.
const NAV_DEBUG := preload("res://scenes/navigation/nav_debug.gd")
## The periodic re-baker.
const NAV_UPDATER := preload("res://scenes/navigation/nav_updater.gd")
## Most wall-clock ms `start` waits for the navigation maps to answer with the house's navmesh (a
## map synchronizes on a worker thread, so a loaded machine is slow in real time, not in frames).
const NAV_SYNC_MS := 5000

## The worlds with no twin space `map_of` found a map in: `[World2D weak ref, World3D weak ref]` by
## the `World2D`'s instance id, what `map_in` answers for a reader that holds the world and no node.
## An entry whose world is gone is dropped the next time one is added, and never answered.
static var _bare: Dictionary = {}

## The planning region, on the world's own navigation map; null with nothing baked (no rooms) or
## once it is freed.
var region: NavigationRegion3D:
	get:
		return _region if is_instance_valid(_region) else null
## What the maps are baked from: the root whose walls and pieces are read, its rooms, the focus a
## district's ring is round and the walkable bounds.
var site: NavSite:
	get:
		return _site
## What hangs on the world's maps (`nav_state.gd`): the steering map, the ring, the avoid maps, what
## each map has yet to take in and what was learned of them. Null with nothing baked; it ends with
## the one teardown (`_teardown`).
var state: NavState:
	get:
		return _state
## The re-baker (`nav_updater.gd`): its `timer` and whether it is `enabled`.
var updater: NAV_UPDATER:
	get:
		return _updater
## The holes overlay (`nav_debug.gd`): what it draws is read by its `furniture_holes` and
## `character_holes`, and it is shown by `show_holes`.
var overlay: NAV_DEBUG:
	get:
		return _debug
## What `region`, `site`, `updater` and `overlay` read.
var _region: NavigationRegion3D = null
var _state: NavState = null
var _site: NavSite = null
var _debug: NAV_DEBUG = null
var _updater: NAV_UPDATER = null
## What `stopped_vehicles` answers from.
var _vehicles := NavVehicles.new()
## The holes `clear_of_furniture` last read, without and with the stopped vehicles', and the
## physics frame it read them on.
var _pieces: Array = []
var _holes: Array = []
var _holes_frame := -1


## The nav leaves the tree: the teardown, if the planning region's exit has not run it.
func _exit_tree() -> void:
	_teardown()


## Bake the nav of a world under `parent` (a node in the tree), all of it in this call: the planning
## region on the world's own navigation map, covering `rooms` (each `{ key, type, rect }` with a
## world-space `rect`) minus the walls' twins and the solid pieces of `root`; its steering regions,
## with the characters at rest carved too; a district's planning ring; then the holes overlay (not
## shown) and the re-baker (not ticking: `start`). `of_site` is `{ root, rooms, focus, bounds,
## agent_radius }`: `root` the node whose walls and pieces are read (the house, or the district),
## `focus` the rooms of the building the match is fought in (a district's ring is round them),
## `bounds` the walkable rect when it is more than the rooms and a ring of `NavBuilder.BOUNDS_PAD`
## round them (a district's streets; world space), the last three optional. With no rooms nothing is
## baked and `region` is null.
static func add(parent: Node, of_site: Dictionary) -> NavWorld:
	var nav := NavWorld.new()
	nav.name = "NavWorld"
	var baked_from := NavSite.new(
		of_site["root"],
		of_site["rooms"],
		of_site.get("agent_radius", NavBuilder.AGENT_RADIUS),
		of_site.get("bounds", Rect2()),
	)
	baked_from.focus = of_site.get("focus", [])
	parent.add_child(nav)
	nav._build(baked_from)
	return nav


## The site of the nav that holds the planning region `held`; null when none does.
static func site_holding(held: Node) -> NavSite:
	var nav := held.get_parent() as NavWorld
	return null if nav == null else nav.site


## The state of the nav that holds the planning region `held`; null when none does.
static func state_holding(held: Node) -> NavState:
	var nav := held.get_parent() as NavWorld
	return null if nav == null else nav.state


## The nav whose planning region stands on the navigation map `map`, the last added of those that
## share it; null when none does (or its region has left the tree), and for any other map (the
## steering, ring and avoid maps are the nav's, but not its planning map).
static func on(map: RID) -> NavWorld:
	var nav := NavState.owner_of(map)
	return nav if nav != null and nav.state.planning == map else null


## The game frames an avoid map's bake lands after its start in the world whose planning map is
## `map` (`NavBake.frames_for`: it follows the district's floor); `NavBakeConfig.avoid_frames`
## with no nav on `map`.
static func avoid_frames(map: RID) -> int:
	var nav := on(map)
	if nav == null:
		return NavBakeConfig.avoid_frames
	return NavBake.frames_for(nav.site, true)


## The frames the avoid bake of the world whose planning map is `map` lands after the base count
## (`NavBakeConfig.avoid_frames`; `NavBake.avoid_frames_over`): what its floor adds, 0 on a floor no
## bigger than the one the count was measured on and with no nav on `map`.
static func avoid_frames_over(map: RID) -> int:
	var nav := on(map)
	return 0 if nav == null else NavBake.avoid_frames_over(nav.site)


## The planning map of the world `node` stands in; invalid for a node outside the tree.
static func map_of(node: Node) -> RID:
	if node == null or not node.is_inside_tree():
		return RID()
	var viewport := node.get_viewport()
	var world := viewport.find_world_2d()
	var twins := TwinWorlds.world_in(world)
	if twins != null:
		return twins.navigation_map
	var world3d := viewport.find_world_3d()
	_remember_bare(world, world3d)
	return world3d.navigation_map


## The planning map of `world` (the `World2D` the sim's nodes stand in), for a reader that holds it
## and no node; invalid for a world with no twin space that `map_of` has not been asked about, and
## for one whose 3D world is gone.
static func map_in(world: World2D) -> RID:
	var twins := TwinWorlds.world_in(world)
	if twins != null:
		return twins.navigation_map
	var entry: Array = _bare.get(world.get_instance_id(), [])
	if entry.size() == 2 and entry[0].get_ref() == world:
		var world3d: World3D = entry[1].get_ref()
		if world3d != null:
			return world3d.navigation_map
	return RID()


## Note that `world`'s map is `world3d`'s, dropping the notes of worlds that are gone. A note
## already held is left alone, so a `map_of` asked again does no work (the dead notes go at the next
## new one).
static func _remember_bare(world: World2D, world3d: World3D) -> void:
	var held: Array = _bare.get(world.get_instance_id(), [])
	if held.size() == 2 and held[0].get_ref() == world and held[1].get_ref() == world3d:
		return
	for id: int in _bare.keys():
		var entry: Array = _bare[id]
		if entry[0].get_ref() == null or entry[1].get_ref() == null:
			_bare.erase(id)
	_bare[world.get_instance_id()] = [weakref(world), weakref(world3d)]


## The nav `id` while it stands in the tree, else null.
static func _standing(id: int) -> NavWorld:
	var nav := instance_from_id(id) as NavWorld
	return nav if nav != null and nav.is_inside_tree() else null


## The wait of `start`: two physics frames (the walls' twins go live on a step), then until the nav
## `id` is `settled`, at most `NAV_SYNC_MS` of real time (an error past it); then its ticks start
## and `waiting` ends, in the one continuation of a physics step's signal. A nav gone meanwhile
## starts nothing, and `waiting` still ends. Static, and told the nav by id: a coroutine of a node
## freed during its wait never resumes, and would leave the caller waiting for good.
static func _wait_then_start(id: int, tree: SceneTree, waiting: Wait) -> void:
	for i in 2:
		if _standing(id) == null:
			break
		await tree.physics_frame
	var deadline := Time.get_ticks_msec() + NAV_SYNC_MS
	var nav := _standing(id)
	while nav != null and not nav.settled():
		if Time.get_ticks_msec() > deadline:
			push_error("NavWorld: the navigation maps did not take in the house within %d ms"
					% NAV_SYNC_MS)
			break
		await tree.physics_frame
		nav = _standing(id)
	if nav != null:
		nav.updater.start()
	waiting.ended.emit()


## Start the re-baker's ticks. With `wait`, only once the maps answer: `await` the call, which
## returns on the frame the world's bodies are placed on, a continuation of a physics step's signal
## whatever point of a frame it was made at, so the ticks fall the same against the fight in every
## run. Without it they start at once, in the phase of the call. Returns what the `await` waits on
## (null when there is nothing to wait for).
func start(wait := true) -> Variant:
	if not wait or not is_inside_tree():
		_updater.start()
		return null
	var waiting := Wait.new()
	NavWorld._wait_then_start(get_instance_id(), get_tree(), waiting)
	return waiting.ended


## The one ready rule: the planning map (and a district's ring) answers with every region baked
## onto it, and so does the steering map, when it has one (`NavBuilder.ready`).
func settled() -> bool:
	if _state == null:
		return NavReady.plain(NavWorld.map_of(self))
	return _state.ready(_state.planning) and (
		not _state.steering.is_valid() or _state.ready(_state.steering))


## Show or hide the holes overlay.
func show_holes(shown: bool) -> void:
	if is_instance_valid(_debug):
		_debug.show_holes = shown
		_debug.queue_redraw()


## Re-bake now, moved or not, the way a tick of the re-baker does (`nav_updater.gd`, `rebake_now`):
## the planning region (and the ring) on a worker thread, `done` called once they have landed, and
## the steering regions in this call. `steering_only` leaves the planning map alone and calls `done`
## in the call. Returns the planning bakes started (the region's, then the ring's).
func rebake_now(done := Callable(), steering_only := false) -> Array[NavBake]:
	return _updater.rebake_now(done, steering_only)


## The vehicles carved out of the maps, those stood still for `NavVehicles.stop_time`, as
## `{ outlines: Array, version: int }`: each outline a closed world-space `PackedVector2Array`, the
## vehicle's footprint grown by `NavBuilder.OBSTACLE_MARGIN` (as a piece's hole is), and `version`
## a number that changes only when a vehicle joins, leaves or moves. Read once a physics frame, so
## asking is cheap; the same Dictionary is answered until it changes: do not write to it.
func stopped_vehicles() -> Dictionary:
	return _vehicles.told(_site.house.get_parent())


## Whether `point` (world space) keeps `margin` px from every hole carved for a solid piece (or an
## open door's leaf) under the site's root, or for a stopped vehicle. The holes are read once a
## physics frame, so a caller trying many points pays for one read, and a piece moved after the
## first ask of a frame is seen only from the next. Without `vehicles`, the stopped vehicles are
## left out: the answer as if none stood anywhere.
func clear_of_furniture(point: Vector2, margin: float, vehicles := true) -> bool:
	if Engine.get_physics_frames() != _holes_frame:
		_holes_frame = Engine.get_physics_frames()
		_pieces = NavBuilder.furniture_holes(_site.house)
		_holes = _pieces + stopped_vehicles()["outlines"]
	for poly: PackedVector2Array in _holes if vehicles else _pieces:
		if Geometry2D.is_point_in_polygon(point, poly):
			return false
		for i in poly.size():
			var edge_end: Vector2 = poly[(i + 1) % poly.size()]
			var closest := Geometry2D.get_closest_point_to_segment(point, poly[i], edge_end)
			if closest.distance_to(point) < margin:
				return false
	return true


## Bake the maps of `baked_from`, then add the overlay and the re-baker over them.
func _build(baked_from: NavSite) -> void:
	_site = baked_from
	_bake_maps()
	_debug = NAV_DEBUG.new()
	_debug.name = "NavDebug"
	add_child(_debug)
	_debug.setup(_site.house)
	_updater = NAV_UPDATER.new()
	_updater.name = "NavUpdater"
	add_child(_updater)
	_updater.setup(self)
	_updater.rebaked.connect(_refresh_overlay)


## The planning region on the world's map, its steering regions and, round a district's focus, the
## ring. Nothing with no rooms or outside the tree.
func _bake_maps() -> void:
	var job := NavSource.job(_site, NavBuilder.solid_holes(_site.house))
	if job.is_empty():
		return
	var planning := NavWorld.map_of(self)
	if not planning.is_valid():
		push_error(
			"NavWorld.add: %s is not in the tree, so it has no navigation map" % get_parent())
		return
	NavSource.tune_map(planning)
	var nav_poly := NavSource.bake(job, _site.house.position)
	_region = NavigationRegion3D.new()
	_region.name = "NavRegion"
	_region.position = NavPlan.lift(_site.house.position)
	NavPlan.assign(_region, nav_poly)
	NavSource.remember(_region, job)
	_region.set_navigation_map(planning)  # before it enters the tree, or it takes the viewport's
	_state = NavState.new(get_instance_id(), planning)
	add_child(_region)
	_region.tree_exited.connect(_teardown, CONNECT_ONE_SHOT)
	NavBuilder.add_steering_region(_region, _site, nav_poly)
	_await_regions((_site.rooms[0]["rect"] as Rect2).get_center())
	NavRing.add(_region, _site)


## Note the planning and the steering regions as not yet in their maps' queries, each until one at
## `probe` (a tile: a point of its own navmesh) answers with it.
func _await_regions(probe: Vector2) -> void:
	_state.awaiting.await_region(_state.planning, _region, probe)
	for steering in NavBuilder.steering_regions(_region):
		var at: Vector2 = NavTiles.probe_of(steering, probe)
		if at != Vector2.INF:
			_state.awaiting.await_region(steering.get_navigation_map(), steering, at)


## The one end of the nav's state: frees its steering, ring and avoid maps, forgets what was learned
## of them and leaves the index. Run by the planning region's `tree_exited` or this node's
## `_exit_tree`, whichever comes first; the second is a no-op.
func _teardown() -> void:
	if _state != null:
		_state.teardown()


## Re-snapshot the overlay so it matches the re-baked holes.
func _refresh_overlay() -> void:
	if is_instance_valid(_debug) and is_instance_valid(_site.house):
		_debug.setup(_site.house)


## What an `await` of `start` waits on: kept by the waiting coroutine, not by the nav, so it ends
## even when the nav is gone.
class Wait:
	extends RefCounted


	signal ended
