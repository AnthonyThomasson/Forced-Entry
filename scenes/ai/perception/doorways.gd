class_name Doorways
extends RefCounted
## AI PERCEPTION sub-domain — DOORWAYS. What everyone in a match knows about getting through its
## house's doorways into its rooms (`docs/tactical-entry.md`): for each opening, entered into one
## of the rooms it joins, the door's frame (its outward normal and the axis along its wall), the
## stack slots in single file against the wall on either side, the pie arc a point man sweeps from,
## and the four corners of the room behind, each tagged hard (unseen from just outside the
## threshold) or soft. The claims on an opening and the stack they make are the stack module's
## (`stack/`: `StackClaim`, `ClaimLedger`, `DoorStack`), which lays its slots in this geometry; it
## depends on the geometry, which loads none of it.
##
## ONE PER HOUSE, like its nav (`NavWorld`): the match builder builds one on the staged house
## (`MatchBuilder.stage`, interface 23) and hands it to every NPC, squad and the human's stack
## (`SiteInfo.doorways`); a world with no house, an NPC brought into no site and a `SiteInfo` with
## nothing set hold an empty one (`Doorways.new()`). Nothing looks one up. Its doorways and rooms
## are fixed for its life; it finds the navigation map and physics space of its own world, and a
## freed world answers as an empty map. A way in is laid once, the first time it is asked for on a
## baked map, and kept; on a map not yet baked it is answered and not kept. Corners, defend spots
## and ambush posts are judged from a standing eye with no viewer, whoever asks (`vision`). The
## tunables are `DoorwayConfig`'s.
##
## Everything worked out of the house is kept here, once, for everyone, and dies with the match:
## the ways in (`geometry`), each doorway's VIEW area (`door_view`, which a split stack is judged by
## too: `cuts_view`, `docs/tactical-entry.md` E19), the ambush posts ranked (`posts`) and the sets
## of bodies walks are carved round (`body_maps`). The walk that keeps out of the views is each
## NPC's (`agent_door_views.gd`, which reads these doorways; this file loads none of it).
##
## Three parts, built once with it, each handed the doorways or what it needs at the call and
## holding nothing of them: `posts` (where an ordered defender or ambusher stands,
## entry/entry_posts.gd), `slots` (where a stack stands and walks, entry/entry_slots.gd) and
## `body_maps` (entry/entry_body_maps.gd).
##
## Pure geometry over the house's openings (`WorldGen.get_openings`), its rooms, the nav map (slots
## and pie points are snapped onto it) and sight rays (via the vision sense). No policy: it never
## decides which door, which slot or when to go.

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const DoorwayGeometry := preload("res://scenes/ai/perception/doorway_geometry.gd")
const StackGround := preload("res://scenes/ai/perception/stack_ground.gd")
const WalkModel := preload("res://scenes/ai/perception/walk_model.gd")
const AgentVision := preload("res://scenes/ai/perception/agent_vision.gd")
const EntryViewAreas := preload("res://scenes/ai/perception/entry/entry_view_areas.gd")
const EntrySlots := preload("res://scenes/ai/perception/entry/entry_slots.gd")
const EntryPosts := preload("res://scenes/ai/perception/entry/entry_posts.gd")
const EntryBodyMaps := preload("res://scenes/ai/perception/entry/entry_body_maps.gd")
## How far (px) outside the threshold the "entry point" is that a corner is judged hard or soft
## from.
const ENTRY_POINT_DEPTH := 24.0
## Slots worked out per side: a fuller team queues in the last one.
const MAX_SLOTS := StackGround.MAX_SLOTS
## How many bodies go into a room too small for the team (`short_room`): the point and the second,
## who take its corners.
const SHORT_ROOM_CAPACITY := 2
## A body's radius (px): a slot against the wall stands clear of the doorway's opening by it, one on
## the open floor off its axis.
const SLOT_BODY := 14.0
## The step (px) a side's wall is walked along in.
const SLOT_STEP := 4.0
## How far (px) off a route a body may stand and still shape a way round it (`slot_reach`).
const BODY_CORRIDOR := 64.0

## The sight sense corners, defend spots and posts are judged with: a standing eye with no viewer,
## always on.
var vision: RefCounted = AgentVision.new()
## Where a member ordered to defend a room or ambush a doorway stands (`posts.defend_spot(self, …)`,
## `posts.ambush_spot(self, …)`); see entry/entry_posts.gd.
var posts: RefCounted = EntryPosts.new()
## Where a stack may stand and walk at a doorway (`slots.lay(self, …)`, `slots.on_stack_side(self,
## …)`); see entry/entry_slots.gd.
var slots: RefCounted = EntrySlots.new()
## The sets of bodies walks in this house are carved round (`slot_reach`).
var body_maps: RefCounted = EntryBodyMaps.new()
## The world the house stands in, whose navigation map and physics space it reads (null: none).
var _world: Node
## The house's doorways (`{ pos, width, front, exit, rooms }`).
var _openings: Array
## The house's rooms (`{ key, type, rect }`).
var _rooms: Array
## "<opening id>><room key>" -> the geometry of that way in, laid on a baked map.
var _ways := {}
## "<opening id>><room key>@<depth>" -> the view out of that doorway (a polygon), laid on a baked
## map.
var _views := {}
## The physics frame `warm_geometry` last laid a way in, one a frame.
var _warmed_frame := -1
## Whether `warm_geometry` has found every way in laid.
var _all_laid := false


## The doorways of the house whose openings (`house_openings`) and rooms (`house_rooms`) stand in
## `world` (all empty: none).
func _init(world: Node = null, house_openings: Array = [], house_rooms: Array = []) -> void:
	_world = world
	_openings = house_openings.duplicate()
	_rooms = house_rooms.duplicate()


## The house's doorways.
func openings() -> Array:
	return _openings


## The house's rooms.
func rooms() -> Array:
	return _rooms


## The house's doorway whose `HouseRooms.opening_id` is `id`, or `{}`.
func opening_of(id: String) -> Dictionary:
	for o in _openings:
		if HouseRooms.opening_id(o) == id:
			return o
	return {}


## The rect of room `key`, or an empty Rect2.
func room_rect(key: String) -> Rect2:
	return HouseRooms.by_key(_rooms, key).get("rect", Rect2())


## The view out of doorway `id` seen from inside room `into` through it, as a polygon in world space
## (`entry/entry_view_areas.gd` `view_of`); empty when either is unknown or the map is not baked.
## Laid once per doorway on a baked map and kept, for everyone: a door leaf stops its rays where it
## stands at that first ask.
func door_view(id: String, into: String) -> PackedVector2Array:
	var key := "%s>%s@%d" % [id, into, int(DoorwayConfig.door_view_depth)]
	if _views.has(key):
		return _views[key]
	var opening := opening_of(id)
	var room := HouseRooms.by_key(_rooms, into)
	var space := _space()
	if opening.is_empty() or room.is_empty() or space == null or not NavBuilder.ready(_map()):
		return PackedVector2Array()
	var in_front := Rect2()
	for k in opening.get("rooms", []):
		if str(k) != into:
			in_front = room_rect(str(k))
	var view := EntryViewAreas.view_of(vision, opening, room["rect"], in_front, space)
	_views[key] = view
	return view


## The doorways an NPC standing in room `here_key` ("" = outside) can go through into a room: an
## outer door from outside, any door of its room into the room on the far side. Each
## `{ id, into, pos, width, front }`.
func entries_from(here_key: String) -> Array:
	var out: Array = []
	for o in _openings:
		var into: Variant = HouseRooms.beyond(o, here_key)
		if into == null or into == "":
			continue
		out.append({
			"id": HouseRooms.opening_id(o), "into": into, "pos": o["pos"],
			"width": float(o.get("width", 80.0)), "front": bool(o.get("front", false)),
		})
	return out


## Every doorway of room `room_key`, outer doors (to outside) included: where something can come
## from. Each `{ id, pos, width }`, in the order the house lists them. A resting NPC watches these
## (`Watch.idle_gaze`).
func room_doorways(room_key: String) -> Array:
	var out: Array = []
	for o in _openings:
		if HouseRooms.joins(o).has(room_key):
			out.append({
				"id": HouseRooms.opening_id(o),
				"pos": o["pos"],
				"width": float(o.get("width", 80.0)),
			})
	return out


## The doorways out of room `room_key` (one already cleared) that lead on into another room that
## `is_cleared` (a Callable on the room key) says is not cleared, other than doorway `exclude_id`
## (the one the NPC came in by). Doors to outside are left out. Each `{ id, into, pos, width }`.
## What the team covers once it has cleared a room (E8).
func watch_doors(room_key: String, exclude_id: String, is_cleared: Callable) -> Array:
	return entries_from(room_key).filter(
		func(e): return e["id"] != exclude_id and not is_cleared.call(e["into"]),
	)


## Whether a walk from `from` reaches `to` with a body standing at each of `bodies` (world points:
## the body a walk is held by and the others at rest it sees) in its way at body width (`SLOT_BODY`,
## and `NavBuilder.OBSTACLE_MARGIN` round it as the steering map carves a body at rest), by any way
## at all: 1 when the route on the planning map with them carved (an avoid route,
## `body_maps.way_round`, its map kept per set of bodies) ends within
## `WalkModel.AVOID_REACH` of `to`, or within `WalkModel.LAST_LEG` of it with the plain way on
## from there that long at most and passing none of `bodies` closer than `WalkModel.pass_limit`
## allows (a slot between two taken ones lies inside their carved margins, and a walk goes in by
## that last leg); 0 when it does
## not, -1 while that map is still being baked (asking starts the bake). Only the bodies within
## `BODY_CORRIDOR` of the plain route are carved first; a way round that leaves that corridor and
## passes a body not carved (within its margin and the agent's radius of the route) has it carved
## too and is asked again, once. What an entry asks before it reads a hold as sealing its slot for
## good (E2). 1 when a body would have to be carved and there is no planning region to carve it
## from; otherwise the plain way is judged.
func slot_reach(from: Vector2, to: Vector2, bodies: Array) -> int:
	var map := _map()
	if not NavBuilder.ready(map):
		return 1
	var path := NavBuilder.route(map, from, to)
	var near := bodies if path.size() < 2 else _bodies_near(bodies, path, BODY_CORRIDOR)
	var goal := NavBuilder.snap(map, to)
	# How far the way's end stops from the slot: the plain way's, until a carved one is asked.
	var end_gap := path[path.size() - 1].distance_to(goal)
	for ask in 2:
		if near.is_empty():
			break
		var carved: Dictionary = body_maps.way_round(
			map, near, SLOT_BODY + NavBuilder.OBSTACLE_MARGIN, from, to,
		)
		if carved.is_empty():
			return 1  # No planning region to carve.
		if carved.has("pending"):
			return -1
		path = carved["path"]
		end_gap = carved["end_gap"]
		# The way round may leave the corridor of the plain one and meet a body it did not carve:
		# carve those too and ask again (once: a set is a bake only when it is new).
		var more := _bodies_near(
			bodies.filter(func(b: Vector2) -> bool: return not near.has(b)),
			path,
			SLOT_BODY + NavBuilder.OBSTACLE_MARGIN + NavBuilder.AGENT_RADIUS,
		)
		if more.is_empty() or ask == 1:
			break
		near = near + more
	if end_gap <= WalkModel.AVOID_REACH:
		return 1
	var end := path[path.size() - 1]
	return 1 if _last_leg_clear(map, end, goal, bodies) else 0


## The bodies of `bodies` within `reach` of the route `path`: with `BODY_CORRIDOR` of the plain
## route, the only ones a carved way round is likely held by; with a carved body's margin and the
## agent's radius of a carved route, the ones it would walk into.
func _bodies_near(bodies: Array, path: PackedVector2Array, reach: float) -> Array:
	var out: Array = []
	for b: Vector2 in bodies:
		for i in range(1, path.size()):
			if (Geometry2D.get_closest_point_to_segment(b, path[i - 1], path[i]).distance_to(b)
					<= reach):
				out.append(b)
				break
	return out


## Whether the last leg of `slot_reach`, walked plain on `map` from a route's `end` to `goal`, is at
## most `WalkModel.LAST_LEG` long and passes none of `bodies` closer than `WalkModel.pass_limit`
## allows.
func _last_leg_clear(map: RID, end: Vector2, goal: Vector2, bodies: Array) -> bool:
	var leg := NavBuilder.route(map, end, goal)
	var longest := WalkModel.LAST_LEG
	if end.distance_to(goal) > longest or NavBuilder.path_length(leg) > longest:
		return false
	for b: Vector2 in bodies:
		var limit := WalkModel.pass_limit(end.distance_to(b))
		for i in range(1, leg.size()):
			if (Geometry2D.get_closest_point_to_segment(b, leg[i - 1], leg[i]).distance_to(b)
					< limit):
				return false
	return true


## The geometry of going through opening `id` into room `into` (`doorway_geometry.gd`), or null when
## either is unknown. Laid once on a baked nav map and kept; its stack's ground (`EntrySlots.lay`)
## is laid only on a baked map.
func geometry(id: String, into: String) -> DoorwayGeometry:
	var key := "%s>%s" % [id, into]
	if _ways.has(key):
		return _ways[key]
	var opening := opening_of(id)
	var room := HouseRooms.by_key(_rooms, into)
	if opening.is_empty() or room.is_empty():
		return null
	var map := _map()
	var g := _build(opening, room, map, _space())
	if NavBuilder.ready(map):
		_ways[key] = g  # Only keep what was snapped onto a baked map.
	return g


## Lay one way in nobody has laid yet (`geometry`), at most one a physics frame, once the map is
## baked: called every SEE pass, so the doorways are laid in the first frames after the bake rather
## than in the middle of a decision. Once every way in is laid it looks no more.
func warm_geometry() -> void:
	var frame := Engine.get_physics_frames()
	if _all_laid or frame == _warmed_frame:
		return
	if _space() == null or not NavBuilder.ready(_map()):
		return
	for o in _openings:
		for k in o.get("rooms", []):
			if not _ways.has("%s>%s" % [HouseRooms.opening_id(o), k]):
				_warmed_frame = frame
				geometry(HouseRooms.opening_id(o), str(k))
				return
	_all_laid = true


## Lay out one entry: the door's frame from the room edge it sits on, then slots, pie arc, corners
## and the stack's ground, gathered in one record the geometry is made from once, never kept.
func _build(
	opening: Dictionary,
	room: Dictionary,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> DoorwayGeometry:
	var pos: Vector2 = opening["pos"]
	var rect: Rect2 = room["rect"]
	var out := -HouseRooms.normal_into(rect, pos)
	var along := out.orthogonal()
	var wall := {
		1: HouseRooms.wall_length(rect, pos, along),
		-1: HouseRooms.wall_length(rect, pos, -along),
	}
	var rec := {
		"id": HouseRooms.opening_id(opening), "into": str(room["key"]), "pos": pos,
		"width": float(opening.get("width", 80.0)), "out": out, "along": along,
		"side": _longer_side(wall),
	}
	_lay_rows(rec, map)
	rec["corners"] = _corners(rec, rect, map, space)
	rec["room"] = rect
	rec["depth"] = HouseRooms.wall_length(rect, pos, -out)
	rec["capacity"] = (SHORT_ROOM_CAPACITY
			if minf(rect.size.x, rect.size.y) < DoorwayConfig.short_room
			else MAX_SLOTS)
	rec["kind"] = "wall"
	rec["files"] = {
		1: rec["slots"][1].map(func(p): return { "point": p, "row": 1 }),
		-1: rec["slots"][-1].map(func(p): return { "point": p, "row": 1 }),
	}
	if NavBuilder.ready(map) and space != null:
		slots.lay(self, rec, opening, map, space)
	return DoorwayGeometry.new(rec)


## The side (1 / -1) with more wall to stack against of `wall` (`{ 1: px, -1: px }`), 0 when even
## (within a px).
func _longer_side(wall: Dictionary) -> int:
	if absf(wall[1] - wall[-1]) >= 1.0:
		return 1 if wall[1] > wall[-1] else -1
	return 0


## Lay the first stack slots and the pie arc of the entry framed in `rec` (its `pos`, `width`, `out`
## and `along`) on `map`: sets `slots` and `pie` (`{ 1: [..], -1: [..] }`, snapped) and `lookouts`
## (the points as laid out: side 1's slots and pie, then side -1's).
func _lay_rows(rec: Dictionary, map: RID) -> void:
	var pos: Vector2 = rec["pos"]
	var out: Vector2 = rec["out"]
	var along: Vector2 = rec["along"]
	var width: float = rec["width"]
	var by_slot := {}
	var pie := {}
	var lookouts: Array = []
	for s in [1, -1]:
		var row: Array = []
		for k in MAX_SLOTS:
			var lateral := width * 0.5 + 18.0 + k * DoorwayConfig.stack_spacing
			lookouts.append(pos + out * DoorwayConfig.wall_standoff + along * s * lateral)
			row.append(NavBuilder.snap(map, lookouts[-1]))
		by_slot[s] = row
		pie[s] = _pie_arc(rec, s, lookouts, map)
	rec["slots"] = by_slot
	rec["pie"] = pie
	rec["lookouts"] = lookouts


## The pie arc on side `s` of the entry framed in `rec`, snapped onto `map`: `pie_steps` points
## `pie_radius` from the threshold, each laid out point added to `lookouts` too.
func _pie_arc(rec: Dictionary, s: int, lookouts: Array, map: RID) -> Array:
	var pos: Vector2 = rec["pos"]
	var out: Vector2 = rec["out"]
	var along: Vector2 = rec["along"]
	var arc: Array = []
	var steps := maxi(DoorwayConfig.pie_steps, 2)
	for i in steps:
		# From 55° off the door's axis (clear of the stack against the wall) toward it (25° off), on
		# side `s`.
		var theta := deg_to_rad(lerpf(55.0, 25.0, float(i) / float(steps - 1)))
		lookouts.append(pos + out * cos(theta) * DoorwayConfig.pie_radius
				+ along * s * sin(theta) * DoorwayConfig.pie_radius)
		arc.append(NavBuilder.snap(map, lookouts[-1]))
	return arc


## The four corners of room `rect` behind the entry framed in `rec`, inset `corner_inset` (at most a
## quarter of the room's short side) and snapped onto `map`: `[{ pos, near, side, hard }]`, `near`
## on the door's own wall, `hard` unseen from `ENTRY_POINT_DEPTH` outside the threshold.
func _corners(rec: Dictionary, rect: Rect2, map: RID, space: PhysicsDirectSpaceState3D) -> Array:
	var pos: Vector2 = rec["pos"]
	var out: Vector2 = rec["out"]
	var along: Vector2 = rec["along"]
	var inner := rect.grow(-minf(DoorwayConfig.corner_inset, minf(rect.size.x, rect.size.y) * 0.25))
	var entry_point := pos + out * ENTRY_POINT_DEPTH
	# The room's own floor just in from the doorway, that the corners are reached from.
	var threshold := NavBuilder.snap(map, pos - out * ENTRY_POINT_DEPTH)
	var corners: Array = []
	var depth_max := -INF
	var raw := [
		inner.position,
		Vector2(inner.end.x, inner.position.y),
		inner.end,
		Vector2(inner.position.x, inner.end.y),
	]
	for c in raw:
		depth_max = maxf(depth_max, (c - pos).dot(out))
	for c in raw:
		# Kept in the room, on floor the doorway reaches: a corner filled with furniture would snap
		# through the wall beside it, or into a pocket walled off whose route runs round outside.
		var p := NavBuilder.snap_within(map, c, rect, threshold)
		corners.append({
			"pos": p,
			"near": absf((c - pos).dot(out) - depth_max) < 1.0,  # On the door's own wall.
			"side": 1 if (c - pos).dot(along) >= 0.0 else -1,
			"hard": not _sees(space, entry_point, p),
		})
	return corners


## Whether the line `from` → `to` is clear for sight (over low cover; walls and tall furniture block
## it), the rids `exclude` looked through.
func _sees(
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	exclude: Array = [],
) -> bool:
	return space == null or vision.can_see(from, to - from, to, space, exclude)


## Whether the walk from `from` to `to` crosses the view of doorway `g` (E19): it starts outside the
## view (`door_view`) and its plain route crosses the door's axis inside it, in front of the
## door. A walk that starts in the view, or goes round it, does not.
func cuts_view(g: DoorwayGeometry, from: Vector2, to: Vector2) -> bool:
	var map := _map()
	var view := door_view(g.id(), g.into())
	if view.is_empty() or Geometry2D.is_point_in_polygon(from, view):
		return false
	var pos := g.pos()
	var out := g.out()
	var axis := PackedVector2Array([
		pos + out * EntryViewAreas.VIEW_APEX_OUT,
		pos + out * DoorwayConfig.door_view_depth,
	])
	var route: Array = [from] + Array(NavBuilder.route(map, from, to))
	for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(axis, view):
		if _crosses(route, piece):
			return true
	return false


## Whether polyline `route` crosses polyline `piece` anywhere.
func _crosses(route: Array, piece: PackedVector2Array) -> bool:
	for i in range(1, route.size()):
		for j in range(1, piece.size()):
			if Geometry2D.segment_intersects_segment(route[i - 1], route[i], piece[j - 1],
					piece[j]) != null:
				return true
	return false


## The planning map of the house's world, invalid with no world (or a freed one).
func _map() -> RID:
	return NavWorld.map_of(_world) if is_instance_valid(_world) else RID()


## The physics space of the house's world, null with no world (or a freed one).
func _space() -> PhysicsDirectSpaceState3D:
	return TwinSpace.space_of(_world) if is_instance_valid(_world) else null
