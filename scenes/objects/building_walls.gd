class_name BuildingWalls extends RefCounted
## One building's walls, floors and wear (Objects domain, interface 2). Make one per building, with
## the node it stands under, how thick its walls are and their cap's style (`art` (a tiling painter
## id), `color`, `art_opts`; empty = a flat gray line), then `add_room` and `add_floor` each room
## and, once every room and floor stands, `add_wear` it. It holds the rooms itself, so what one
## room's walls and wear owe another's is its business alone: a stretch two rooms share is one wall,
## built once by the room added first, and a mark of wear on it lies on that wall. Buildings know
## nothing of one another.

const WallScript = preload("res://scenes/objects/wall/wall.gd")
const RoomWear = preload("res://scenes/objects/decals/room_wear.gd")
## Two walls this close (px) are along one line, and two that share more than this run along one
## another.
const SEAM_TOLERANCE := 0.5

## The node the building stands under.
var _parent: Node
## Its walls' thickness, px.
var _thickness: float
## Its walls' cap: `art`, `color`, `art_opts`.
var _style: Dictionary
## `{ rect, wall }` per room, in the order added.
var _rooms: Array[Dictionary] = []
## `{ node, definition }` per floor, by its rect.
var _floors: Dictionary = {}


func _init(parent: Node, thickness: float, style: Dictionary) -> void:
	_parent = parent
	_thickness = thickness
	_style = style


## Build the wall of the room `rect` (in the parent's space; it runs along the outline) with those
## of `doorways` (`{ pos, width }`, `pos` on a wall's centre line) that lie on it cut in. Where a
## wall of an earlier room already stands, this one keeps the stretch as a segment (its doorways
## stay cut) and builds nothing. Returns the `Wall`.
func add_room(rect: Rect2, doorways: Array, wall_name: String) -> Node:
	var wall := Node2D.new()
	wall.name = wall_name
	wall.position = rect.position
	wall.script = WallScript

	wall.size = rect.size
	wall.wall_thickness = _thickness
	wall.openings = WallFactory.openings_for(rect, doorways)
	wall.seams = _seams_for(rect)
	wall.art = _style.get("art", "")
	wall.art_color = _style.get("color", Color(0.6, 0.6, 0.6))
	wall.art_opts = _style.get("art_opts", {})

	_parent.add_child(wall)
	_rooms.append({ "rect": rect, "wall": wall })
	return wall


## Build a room's floor (or one with no walls) from the catalogue floor `definition`
## (`FloorFactory.spawn`). `roofed`: a roof stands over it. Returns the `Floor`.
func add_floor(
	rect: Rect2,
	definition: Dictionary,
	floor_name: String,
	roofed := false,
) -> Node:
	var node := FloorFactory.spawn(rect, definition, floor_name, _parent, roofed)
	_floors[rect] = { "node": node, "definition": definition }
	return node


## Build the wear of the room `rect`, which `add_room` must have added: its `clusters`, `{ pos,
## wall, seed }` each (the cluster's centre; the free stretch of wall it is by as `[a, b]`, its
## centre line between two points, or `[]`; the seed of its marks), all in the parent's space. The
## marks follow the room's floor (an empty definition's with no floor). Add it once every room and
## floor stands, so it draws over them all (a floor added after it gets no wear). The room's wall
## and floor get it as their `wear`; a mark on a stretch another room's wall owns lies on that wall
## (its `neighbour_wear`), for the 3D render to lay. Returns the room's wear node (`RoomWear`).
func add_wear(rect: Rect2, clusters: Array, wear_name: String) -> Node2D:
	assert(
		_rooms.any(func(room: Dictionary) -> bool: return room["rect"] == rect),
		"add_wear: no room was added at %s" % rect,
	)
	var room_floor: Dictionary = _floors.get(rect, {})
	var laid: Node2D = RoomWear.new()
	laid.name = wear_name
	laid.setup(rect, room_floor.get("definition", {}), _thickness, clusters)
	for room in _rooms:
		if room["rect"] == rect:
			room["wall"].wear = laid
		else:
			_lend_marks(laid, room["wall"])
	if room_floor.has("node"):
		room_floor["node"].wear = laid
	_parent.add_child(laid)
	return laid


## The stretches of `rect`'s walls that run along a wall of an earlier room, as `Wall.seams` takes
## them: `{ side, from, to }`, along the side from its start corner. The first room's thickness is
## the shared stretch's, which is why a building has one thickness.
func _seams_for(rect: Rect2) -> Array:
	var cut: Array = []
	for room in _rooms:
		_along(cut, rect, room["rect"], true)
		_along(cut, rect, room["rect"], false)
	return cut


## Append to `cut` the stretches the walls of `rect` that run along x (`horizontal`: its top and
## bottom) or along y (its left and right) have in common with those of `other`.
static func _along(cut: Array, rect: Rect2, other: Rect2, horizontal: bool) -> void:
	var fixed := 1 if horizontal else 0  # the coordinate a wall's line is at
	var span := 1 - fixed  # the one it runs along
	var sides: Array = (
		[WallScript.Side.TOP, WallScript.Side.BOTTOM]
		if horizontal
		else [WallScript.Side.LEFT, WallScript.Side.RIGHT]
	)
	var mine := Vector2(rect.position[span], rect.end[span])
	var theirs := Vector2(other.position[span], other.end[span])
	for i in 2:
		var line: float = rect.position[fixed] if i == 0 else rect.end[fixed]
		for other_line: float in [other.position[fixed], other.end[fixed]]:
			if absf(line - other_line) < SEAM_TOLERANCE:
				_overlap(cut, sides[i], mine, theirs)


## Append to `cut` the stretch `side` of a wall spanning `mine` (low, high) has in common with a
## wall along the same line spanning `other`, as `{ side, from, to }` along it from `mine.x`.
static func _overlap(cut: Array, side: int, mine: Vector2, other: Vector2) -> void:
	var from := maxf(mine.x, other.x) - mine.x
	var to := minf(mine.y, other.y) - mine.x
	if to - from > SEAM_TOLERANCE:
		cut.append({ "side": side, "from": from, "to": to })


## Tell the wall `other` (not the room's own) of `wear` if a mark of it lies on a segment `other`
## owns: a stretch two rooms share is built once, so the room that does not own it has its marks on
## the wall that does (`Wall.neighbour_wear`).
static func _lend_marks(wear: Node2D, other: Node2D) -> void:
	var segments: Array = other.wall_segments()
	for mark: Dictionary in wear.wall_marks():
		var at: Vector2 = wear.position + (mark["at"] as Vector2) - other.position
		for i in segments.size():
			var seg: PackedVector2Array = segments[i]
			var off := Geometry2D.get_closest_point_to_segment(at, seg[0], seg[1]).distance_to(at)
			if off < 1.0 and other.has_segment(i):
				other.neighbour_wear.append(wear)
				return
