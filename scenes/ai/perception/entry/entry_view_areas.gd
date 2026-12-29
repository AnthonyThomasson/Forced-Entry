extends RefCounted
## AI PERCEPTION sub-domain — a doorway's VIEW AREA (`docs/tactical-entry.md` E18): the polygon
## outside a doorway that someone inside the room sees through it, laid out from the walls and the
## door leaves as they stand when it is laid (furniture and characters are looked through).
## Read through `Doorways.door_view`, which lays each once and keeps it for everyone; the walk that
## keeps out of the views is each NPC's (`agent_door_views.gd`), and the slot rules frame the same
## view (`EntrySlots`, `view_ends`). Static, preloaded (no `class_name`).

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
## How far (px) off the wall plane a doorway view's rays start (clear of the wall's thickness), and
## how many rays one fan casts along each side edge of the view and across its far edge.
const VIEW_APEX_OUT := 8.0
const VIEW_SIDE_RAYS := 6
const VIEW_FAR_RAYS := 10


## The view of `opening` into the room `rect`: the area bounded by the rays from the room's two far
## corners through the opposite jambs, `DoorwayConfig.door_view_depth` px long, stopped at walls
## (`vision.wall_hit`), from three points in the gap, the middle and each jamb, so what one of them
## sees past a wall's end counts. It lies in the room (or the open) in front of the doorway: it does
## not run on through the next doorway into `in_front`, the room there (a zero rect: the open).
static func view_of(
	vision: RefCounted,
	opening: Dictionary,
	rect: Rect2,
	in_front: Rect2,
	space: PhysicsDirectSpaceState3D,
) -> PackedVector2Array:
	var view := _fans(vision, opening, rect, space)
	if in_front.size == Vector2.ZERO:
		return view
	var front_ring := PackedVector2Array([
		in_front.position,
		Vector2(in_front.end.x, in_front.position.y),
		in_front.end,
		Vector2(in_front.position.x, in_front.end.y),
	])
	var cut: Array = Geometry2D.intersect_polygons(view, front_ring)
	if cut.is_empty():
		return view
	cut.sort_custom(func(a, b): return absf(_area(a)) > absf(_area(b)))
	return cut[0]


## The fans of the view of `opening` into the room `rect` (`view_of`), merged.
static func _fans(
	vision: RefCounted,
	opening: Dictionary,
	rect: Rect2,
	space: PhysicsDirectSpaceState3D,
) -> PackedVector2Array:
	var pos: Vector2 = opening["pos"]
	var out := -HouseRooms.normal_into(rect, pos)
	var along := out.orthogonal()
	var half := float(opening.get("width", 80.0)) * 0.5
	var jambs := [pos - along * half, pos + along * half]
	var boundary := _view_boundary(rect, pos, out, jambs)
	var merged: Array = []
	for apex in [pos, jambs[0] + along * 2.0, jambs[1] - along * 2.0]:
		var ring := _view_fan(vision, space, apex + out * VIEW_APEX_OUT, jambs, boundary)
		if merged.is_empty():
			merged = [ring]
			continue
		var fused := Geometry2D.merge_polygons(merged[0], ring)
		var outer: Array = fused.filter(
			func(poly: PackedVector2Array) -> bool:
				return not Geometry2D.is_polygon_clockwise(poly)
		)
		if outer.size() == 1:
			merged = [outer[0]]
	return merged[0]


## The outline of a doorway view, from jamb to jamb (`jambs`, of the doorway at `pos` whose wall
## faces `out`, away from room `rect`) the long way round, sampled for the rays: each jamb is seen
## past by the far corner of the room on the other side of the door's axis,
## `DoorwayConfig.door_view_depth` px out.
static func _view_boundary(rect: Rect2, pos: Vector2, out: Vector2, jambs: Array) -> Array:
	var jamb_a: Vector2 = jambs[0]
	var jamb_b: Vector2 = jambs[1]
	var ends := view_ends(rect, pos, out, jambs, DoorwayConfig.door_view_depth)
	var end_a: Vector2 = ends[0]
	var end_b: Vector2 = ends[1]
	var boundary: Array = []
	for i in range(1, VIEW_SIDE_RAYS + 1):
		boundary.append(jamb_a.lerp(end_a, float(i) / VIEW_SIDE_RAYS))
	for i in range(1, VIEW_FAR_RAYS):
		boundary.append(end_a.lerp(end_b, float(i) / VIEW_FAR_RAYS))
	for i in range(VIEW_SIDE_RAYS, 0, -1):
		boundary.append(jamb_b.lerp(end_b, float(i) / VIEW_SIDE_RAYS))
	return boundary


## The far ends of the view out of the doorway at `pos` (whose wall faces `out`, away from room
## `rect`), `[end a, end b]`, one per jamb of `jambs` (`[a, b]`): each `depth` px out from its jamb,
## along the line from the far corner that sees past it (`_far_corners`). The view's outline and
## the slot rules' frame of it (`EntrySlots`) both end there.
static func view_ends(rect: Rect2, pos: Vector2, out: Vector2, jambs: Array, depth: float) -> Array:
	var seen_by := _far_corners(rect, pos, out)
	var jamb_a: Vector2 = jambs[0]
	var jamb_b: Vector2 = jambs[1]
	return [
		jamb_a + (jamb_a - (seen_by[0] as Vector2)).normalized() * depth,
		jamb_b + (jamb_b - (seen_by[1] as Vector2)).normalized() * depth,
	]


## The two corners of room `rect` farthest from the doorway at `pos` (whose wall faces `out`), as
## `[seeing jamb a, seeing jamb b]`: each jamb is seen past by the far corner on the other side of
## the door's axis.
static func _far_corners(rect: Rect2, pos: Vector2, out: Vector2) -> Array:
	var along := out.orthogonal()
	var corners := [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	corners.sort_custom(func(a, b): return (a - pos).dot(out) < (b - pos).dot(out))
	var far_a: Vector2 = corners[0]
	var far_b: Vector2 = corners[1]
	var for_a: Vector2 = far_a if (far_a - pos).dot(along) > (far_b - pos).dot(along) else far_b
	var for_b: Vector2 = far_b if for_a == far_a else far_a
	return [for_a, for_b]


## One fan of a doorway view: from `eye`, a ray to each point of `boundary`, stopped at the first
## wall, between the two `jambs`.
static func _view_fan(
	vision: RefCounted,
	space: PhysicsDirectSpaceState3D,
	eye: Vector2,
	jambs: Array,
	boundary: Array,
) -> PackedVector2Array:
	var ring := PackedVector2Array([jambs[0]])
	for target in boundary:
		var hit: Dictionary = vision.wall_hit(space, eye, target)
		ring.append(hit["position"] if not hit.is_empty() else target)
	ring.append(jambs[1])
	return ring


## The area of polygon `ring` (positive or negative by its winding).
static func _area(ring: PackedVector2Array) -> float:
	var total := 0.0
	for i in ring.size():
		total += ring[i].cross(ring[(i + 1) % ring.size()])
	return total * 0.5
