class_name NavReady extends RefCounted
## Navigation domain: whether a map answers yet. A map synchronizes on a worker thread, a frame or
## more after a region joins it, and at a match's start the world's map is live with the previous
## navmesh (the menu's, the last match's) and takes the new house in only a frame or so later: until
## a region answers a query, a query still answers from the old mesh. `NavWorld.add` notes each
## region it adds with a probe point, and `NavBuilder.ready` (the one rule every caller uses) is
## true only once each has answered. One per world (`NavState.awaiting`): it dies with the world's
## teardown, so a region that leaves the tree on its own needs no handler.

## What no map awaits (read only).
const _NONE: Array = []

## The regions a map has been given but may not have taken in yet (map RID -> Array of
## `{ region: RID, probe: Vector2 }`). An entry leaves when its region answers, or with its map.
var _awaiting: Dictionary = {}


## Whether `map`, which no world owns, is baked: valid and synchronized at least once.
static func plain(map: RID) -> bool:
	return map.is_valid() and NavPlan.iteration(map) != 0


## Whether `map` alone is baked: valid, synchronized at least once, and has taken in every region
## noted for it.
func taken_in(map: RID) -> bool:
	if not map.is_valid() or NavPlan.iteration(map) == 0:
		return false
	var waiting: Array = _awaiting.get(map, _NONE)
	for i in range(waiting.size() - 1, -1, -1):
		# Asked only after the map's first sync: before it the query is an engine error.
		if NavPlan.owner_at(map, waiting[i]["probe"]) == waiting[i]["region"]:
			waiting.remove_at(i)
	if waiting.is_empty():
		_awaiting.erase(map)
		return true
	return false


## Note that `region`, just added to `map`, is not in the map's queries until one at `probe` (a
## world point on the region) is answered by it.
func await_region(map: RID, region: NavigationRegion3D, probe: Vector2) -> void:
	var waiting: Array = _awaiting.get_or_add(map, [])
	waiting.append({ "region": region.get_rid(), "probe": probe })


## Forget what `map` awaits (it was freed).
func forget(map: RID) -> void:
	_awaiting.erase(map)


## Forget everything (the world is torn down).
func clear() -> void:
	_awaiting.clear()
