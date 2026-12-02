class_name NavState extends RefCounted
## Navigation domain: the state of one world's nav that hangs on its maps, held by its `NavWorld`
## (`NavWorld.state`) and gone with it: the steering map, the planning ring, the avoid maps, what
## each map has yet to take in (`NavReady`), and what was learned of them (`NavSnaps`,
## `NavRoutes`). `teardown` is the one way it all ends: the planning region's `tree_exited` or the
## NavWorld's `_exit_tree`, whichever comes first.
##
## The one static is a weak index, map RID -> the ids of the NavWorlds that own it, and no state: it
## is how a query's map finds its world (`of`, `owner_of`). A NavWorld registers every map it owns
## (planning, steering, ring, each avoid) and unregisters it where it frees it. Two NavWorlds on one
## planning map each keep their own state; a query on the shared planning map goes to the newest
## standing one.

## What no world owns (read only).
const _NONE: Array = []

## Map RID -> the instance ids of the `NavWorld`s that own it, the last registered last: the lone id
## of a steering, ring or avoid map, any number for a shared planning map. Ids only, never state.
static var _owners: Dictionary = {}

## The world's planning map (the World3D's: never made or freed here).
var planning := RID()
## The steering map, made with the first steering region (`steering_map_for`); invalid before.
var steering := RID()
## The planning ring's map (`NavRing.add`) and the rect a query is answered from it in; invalid
## for a world without one.
var ring := RID()
var ring_covered := Rect2()
## The avoid maps (`NavBuilder.avoid_map`): key -> `{ map: RID, region: NavigationRegion3D,
## version: int, baking: bool, asked_frame: int }`, in the order they were made (the idle sweep
## walks it).
var avoid: Dictionary = {}
## The regions each of the world's maps has yet to take in.
var awaiting := NavReady.new()
## What was learned of the maps: `snap`'s answers and `route`'s.
var snaps := NavSnaps.new()
var routes := NavRoutes.new()
var _world_id := 0
## The callables `on_gone` holds, told once at the teardown.
var _gone: Array[Callable] = []
var _torn_down := false


func _init(world_id: int, planning_map: RID) -> void:
	_world_id = world_id
	planning = planning_map
	adopt(planning_map)


## The standing `NavWorld` that owns `map` (the newest, of those that share a planning map), or null
## when none does, as for a map no world made. Standing: its planning region is in the tree.
static func owner_of(map: RID) -> NavWorld:
	var ids: Array = _owners.get(map, _NONE)
	for i in range(ids.size() - 1, -1, -1):
		var nav := instance_from_id(ids[i]) as NavWorld
		if nav != null and nav.region != null and nav.region.is_inside_tree():
			return nav
	return null


## The state of the standing world that owns `map`, or null (see `owner_of`).
static func of(map: RID) -> NavState:
	var nav := owner_of(map)
	return null if nav == null else nav.state


## Whether a query on `map` may be answered: valid, synchronized at least once, and every region
## noted for it taken in, its planning ring too when it is the planning map.
func ready(map: RID) -> bool:
	var ring_map := ring_of(map)
	return awaiting.taken_in(map) and (not ring_map.is_valid() or awaiting.taken_in(ring_map))


## The ring map that goes with `map`: the world's ring when `map` is its planning map, else invalid.
func ring_of(map: RID) -> RID:
	return ring if map == planning else RID()


## The map a query over `points` is answered from: the ring map when it answers and every point
## lies well inside it (`NavRing.MARGIN`), else `map`.
func ring_for(map: RID, points: Array) -> RID:
	if map != planning or not ring.is_valid() or not awaiting.taken_in(ring):
		return map
	for p: Vector2 in points:
		if not ring_covered.has_point(p):
			return map
	return ring


## `ring_for` for the one point `p`, without building the array.
func ring_for_point(map: RID, p: Vector2) -> RID:
	if map != planning or not ring.is_valid() or not awaiting.taken_in(ring):
		return map
	return ring if ring_covered.has_point(p) else map


## The iterations of the planning map `map` and of its ring (-1 without one), as `[district, ring]`.
func iterations(map: RID) -> Array:
	var ring_map := ring_of(map)
	return [
		NavPlan.iteration(map),
		NavPlan.iteration(ring_map) if ring_map.is_valid() else -1,
	]


## Register `map` as one of this world's (a map `NavMaps.make` gave, or the planning map).
func adopt(map: RID) -> void:
	(_owners.get_or_add(map, []) as Array).append(_world_id)


## The steering map, made and registered on first use (a world's steering regions share it).
func steering_map_for() -> RID:
	if not steering.is_valid():
		steering = NavMaps.make()
		adopt(steering)
	return steering


## Make `map` the world's planning ring, answering queries inside `covered`.
func set_ring(map: RID, covered: Rect2) -> void:
	ring = map
	ring_covered = covered
	adopt(map)


## An avoid region left the tree: free its map and forget it, unless the teardown has. The idle
## sweep frees one mid-life.
func release_avoid(key: String, map: RID) -> void:
	if not avoid.has(key) or avoid[key]["map"] != map:
		return
	avoid.erase(key)
	snaps.forget(map)
	routes.forget(map)
	awaiting.forget(map)
	_free(map)


## Call `callable` once, when the world is torn down. False when it already is.
func on_gone(callable: Callable) -> bool:
	if _torn_down:
		return false
	if not _gone.has(callable):
		_gone.append(callable)
	return true


## End the world's nav state: free the avoid, ring and steering maps, forget what was learned, leave
## the index, then tell what `on_gone` holds. Safe to call again.
func teardown() -> void:
	if _torn_down:
		return
	_torn_down = true
	for key: String in avoid:
		_free(avoid[key]["map"])
	avoid.clear()
	if ring.is_valid():
		_free(ring)
		ring = RID()
	if steering.is_valid():
		_free(steering)
		steering = RID()
	awaiting.clear()
	snaps.clear()
	routes.clear()
	_leave(planning)
	var told := _gone
	_gone = []
	for callable in told:
		if callable.is_valid():
			callable.call()


## Leave the index and free `map`.
func _free(map: RID) -> void:
	_leave(map)
	NavMaps.release(map)


## Take `map` out of the index.
func _leave(map: RID) -> void:
	var ids: Array = _owners.get(map, _NONE)
	if ids.is_empty():
		return
	ids.erase(_world_id)
	if ids.is_empty():
		_owners.erase(map)
