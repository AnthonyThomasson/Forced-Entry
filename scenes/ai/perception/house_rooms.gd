extends RefCounted
## AI PERCEPTION sub-domain — HOUSE ROOMS: the lookups over a house's rooms (`{ key, type, rect }`
## dicts, `WorldGen.get_rooms`) that the perception, its snapshot, the doorway views and the entry
## geometry share, so every reader finds a room the same way: the room a world point lies in
## (`at`), its key (`key_at`) and the room with a key (`by_key`); and how a doorway (a
## `WorldGen.get_openings` dict, its `rooms` the keys of the rooms it joins) joins them: the rooms
## it joins (`joins`) and the room it leads into from one of them (`beyond`), which the doorway
## geometry and the team read alike; and a doorway's own frame: its stable id (`opening_id`), the
## way from it into a room (`normal_into`), how far a room runs from it (`wall_length`) and its
## fatal funnel (`in_funnel`). A leaf under the doorway geometry, the views and the stack code
## alike. Static, preloaded (no `class_name`); it loads nothing.

## A doorway's fatal funnel: within its width and this far (px) of its wall plane, either side.
const FUNNEL_DEPTH := 40.0


## The room dict whose rect contains `p`, or empty when `p` is outside every room.
static func at(p: Vector2, list: Array) -> Dictionary:
	for room in list:
		if (room["rect"] as Rect2).has_point(p):
			return room
	return {}


## The key of the room world point `p` lies in (`at`), or "" when it is outside every room.
static func key_at(p: Vector2, list: Array) -> String:
	return str(at(p, list).get("key", ""))


## The room of `list` (`{ key, type, rect }` dicts) with key `key`, or {}.
static func by_key(list: Array, key: String) -> Dictionary:
	for room in list:
		if str(room["key"]) == key:
			return room
	return {}


## The keys of the rooms doorway `o` joins, as Strings: two for a doorway between rooms, one for an
## exterior door.
static func joins(o: Dictionary) -> Array:
	return (o.get("rooms", []) as Array).map(func(k): return str(k))


## The room doorway `o` leads into from room `here` ("" = outside): the other room it joins, "" for
## an exterior door gone out by; null when `o` is not a doorway of `here` (from outside: not an
## exterior door).
static func beyond(o: Dictionary, here: String) -> Variant:
	var keys := joins(o)
	if here == "":
		return keys[0] if keys.size() == 1 else null
	if not keys.has(here):
		return null
	if keys.size() == 1:
		return ""
	return keys[1] if keys[0] == here else keys[0]


## The stable id of doorway `o` ("door_<x>_<y>", its rounded world position): what the snapshot's
## options, the behaviour and the radio call it.
static func opening_id(o: Dictionary) -> String:
	var p: Vector2 = o["pos"]
	return "door_%d_%d" % [roundi(p.x), roundi(p.y)]


## The unit normal pointing into `rect` from the edge door `pos` lies on (the nearest edge). The
## doorway geometry and views read it, and the squad (`ai/team/squad.gd`), which tells which side of
## a doorway's wall a leader clicked.
static func normal_into(rect: Rect2, pos: Vector2) -> Vector2:
	var edges := [
		[absf(pos.x - rect.position.x), Vector2.RIGHT],
		[absf(pos.x - rect.end.x), Vector2.LEFT],
		[absf(pos.y - rect.position.y), Vector2.DOWN],
		[absf(pos.y - rect.end.y), Vector2.UP],
	]
	edges.sort_custom(func(a, b): return a[0] < b[0])
	return edges[0][1]


## How far (px) room `rect` runs from door `pos` toward the axis `dir` (to its edge that way): along
## the wall, how much of it there is to that side's corner; along the door's axis, the room's depth
## (the doorway geometry's `depth` and `from_depth`).
static func wall_length(rect: Rect2, pos: Vector2, dir: Vector2) -> float:
	if absf(dir.x) > 0.5:
		return (rect.end.x - pos.x) if dir.x > 0.0 else (pos.x - rect.position.x)
	return (rect.end.y - pos.y) if dir.y > 0.0 else (pos.y - rect.position.y)


## Whether a point `outward` px off a doorway's wall plane and `lateral` px along it from the
## doorway's centre stands in its fatal funnel: within its half width `half` (grown by `margin`, a
## body's width for a body standing there) and `FUNNEL_DEPTH` of the plane, either side. The one
## funnel test of the doorway geometry and the human's stack.
static func in_funnel(outward: float, lateral: float, half: float, margin := 0.0) -> bool:
	return absf(lateral) < half + margin and absf(outward) < FUNNEL_DEPTH
