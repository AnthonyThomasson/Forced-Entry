extends Node2D
## Navigation domain: an optional, draw-only debug overlay for the baked navigation map. It draws
## the furniture HOLES carved out of the navmesh — the grown solid-furniture footprints the bake
## added as obstructions, so paths route around them, and those of the stopped vehicles, drawn
## alike — and, in another colour, the holes the characters at rest leave in the steering map. It
## snapshots the holes via `NavBuilder.furniture_holes` (in `setup`), so the drawing matches the
## navmesh exactly. The snapshot follows the furniture: `NavWorld` builds this once after the
## initial bake, and calls `setup` again after each re-bake so the overlay re-snapshots at the
## pieces' current positions. A single world-space node (the map is global, not per-NPC). It reads
## nothing back and feeds nothing in. Toggle with `show_holes` (`NavWorld.show_holes`).

## Whether to draw the hole overlay at all, furniture and characters at rest. Off by default.
## Turning it on takes the snapshot of the moment (a district's measuring is a few ms a re-bake, so
## it is taken only while the overlay is drawn).
@export var show_holes: bool = false:
	set(value):
		show_holes = value
		if value:
			_snapshot()
		queue_redraw()
## Fill colour of a carved hole.
@export var hole_color: Color = Color(1.0, 0.2, 0.2, 0.2)
## Outline colour of a carved hole.
@export var outline_color: Color = Color(1.0, 0.35, 0.35, 0.9)
## Fill and outline colours of a hole a living character leaves in the steering map.
@export var character_hole_color: Color = Color(1.0, 0.7, 0.1, 0.2)
@export var character_outline_color: Color = Color(1.0, 0.8, 0.3, 0.9)

## The carved holes, each a closed world-space polygon, snapshotted once at bake time.
var _holes: Array = []
## The stopped vehicles' holes (those of the vehicles in the world the house stands in).
var _vehicle_holes: Array = []
## The holes the characters at rest carve in the steering map (those of the characters in the world
## the house stands in, its parent).
var _character_holes: Array = []
## The house `setup` was given, whose holes the overlay snapshots.
var _house: Node2D = null


## Over the player's view, in its own colours, and never remembered by it.
func _init() -> void:
	ViewLayers.overlay(self)


## Draw each carved hole as a filled polygon + outline. Redraws on a toggle and whenever `setup`
## re-snapshots the holes (the initial bake, then each re-bake).
func _draw() -> void:
	if not show_holes:
		return
	_draw_holes(_holes, hole_color, outline_color)
	_draw_holes(_vehicle_holes, hole_color, outline_color)
	_draw_holes(_character_holes, character_hole_color, character_outline_color)


## Capture the holes a bake of `house` carved, at the furniture's and the characters' current
## positions. Called by `NavWorld` right after the initial bake and again after each re-bake, so the
## overlay stays matched to the live navmesh. The node sits at the world origin so the world-space
## polygons draw as-is.
func setup(house: Node2D) -> void:
	_house = house
	if show_holes:
		_snapshot()
		queue_redraw()


## The furniture holes drawn, each a closed world-space polygon, as of the last snapshot (none was
## taken while `show_holes` stayed off).
func furniture_holes() -> Array:
	return _holes.duplicate()


## The stopped vehicles' holes drawn, as `furniture_holes` is.
func vehicle_holes() -> Array:
	return _vehicle_holes.duplicate()


## The holes of the characters at rest drawn, as `furniture_holes` is.
func character_holes() -> Array:
	return _character_holes.duplicate()


## Take the holes of the house `setup` was given as they stand now.
func _snapshot() -> void:
	if _house == null or not is_instance_valid(_house):
		return
	_holes = NavBuilder.furniture_holes(_house)
	_vehicle_holes = NavVehicles.holes(_house.get_parent())
	_character_holes = NavBuilder.character_holes(_house.get_parent())


## Fill and outline each polygon of `holes`.
func _draw_holes(holes: Array, fill: Color, outline: Color) -> void:
	for poly in holes:
		if (poly as PackedVector2Array).size() < 3:
			continue
		draw_colored_polygon(poly, fill)
		draw_polyline(_closed(poly), outline, 1.5)


## A polygon with its first point repeated at the end, so draw_polyline closes the loop.
func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	out.append(poly[0])
	return out
