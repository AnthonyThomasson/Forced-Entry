extends RefCounted
## AI PERCEPTION sub-domain — what the stores every NPC on a navigation map shares are kept by: the
## ambush posts (`EntryPosts`) and the sets of bodies walks are carved round (`EntryBodyMaps`).
## Static: it holds nothing itself.


## What `store` (map RID -> dictionary: a static its keeper holds) keeps for `map`, made the first
## time it is asked for and dropped when the map's world goes (`NavBuilder.on_map_gone`, hooked
## once, as the entry is made); a map with no planning region keeps nothing (an empty dictionary
## each time).
static func per_map(store: Dictionary, map: RID) -> Dictionary:
	if store.has(map):
		return store[map]
	if not NavBuilder.on_map_gone(map, func() -> void: store.erase(map)):
		return {}
	store[map] = {}
	return store[map]
