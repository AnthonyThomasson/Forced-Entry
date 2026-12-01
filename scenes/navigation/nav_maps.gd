class_name NavMaps extends RefCounted
## Navigation domain: the maps of its own a region is put on (the steering map, the avoid maps, a
## district's planning ring): the one way one is made and the one way it is released, so no release
## leaves what was learned of a map behind. The planning map is the world's own (`NavWorld.map_of`),
## never made or released here.


## A new active map on the bake's cell (`NavSource.tune_map`).
static func make() -> RID:
	var map := NavigationServer3D.map_create()
	NavSource.tune_map(map)
	NavigationServer3D.map_set_active(map, true)
	return map


## Free `map` (one `make` gave) and drop the routes and snaps remembered of it.
static func release(map: RID) -> void:
	NavRoutes.forget(map)
	NavSnaps.forget(map)
	NavigationServer3D.free_rid(map)
