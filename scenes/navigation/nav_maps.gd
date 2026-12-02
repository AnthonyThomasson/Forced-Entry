class_name NavMaps extends RefCounted
## Navigation domain: the maps of its own a region is put on (the steering map, the avoid maps, a
## district's planning ring): the one way one is made and the one way it is released. What was
## learned of a map (its snaps, routes and awaited regions) lives on the world's `NavState`, which
## forgets it where it frees the map. The planning map is the world's own (`NavWorld.map_of`), never
## made or released here.


## A new active map on the bake's cell (`NavSource.tune_map`): a freshly made map has the
## engine's defaults, and the server refuses a navmesh baked with another cell size. It has the
## world's own map's settings, edge connections off: the steering tiles' borders are welded
## (`NavSeams`), so each change to a tile's polygon costs a sync of ~0.3 ms, not ~10
## (`steering-edge-connections.md`).
static func make() -> RID:
	var map := NavigationServer3D.map_create()
	NavSource.tune_map(map)
	NavigationServer3D.map_set_active(map, true)
	return map


## Free `map` (one `make` gave). Only `NavState` calls it for a map it owns: the world's teardown,
## or an avoid map the idle sweep let go.
static func release(map: RID) -> void:
	NavigationServer3D.free_rid(map)
