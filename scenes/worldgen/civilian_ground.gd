class_name CivilianGround
extends RefCounted
## World Generation domain: what the civilians of one site walk and flee over
## (docs/civilians.md), read once by `of` and handed to their controllers: the walkway graph, the
## rects of what is never walked into or is walked round, the rooms to hide in and the house's and
## the district's rects. All in WORLD space, each empty for a site that has none. Whoever is handed
## one only reads it.

## The walkway graph (`DistrictWalkways.of`): its nodes, the neighbours of each and the block of
## each.
var nodes := PackedVector2Array()
var neighbours: Array[PackedInt32Array] = []
var blocks := PackedInt32Array()
## The rects of the towers' rooms, never walked into calmly.
var buildings: Array[Rect2] = []
## The parking lots' rects: no sidewalk, walked round, never across.
var lots: Array[Rect2] = []
## The footprints of what is solid on the streets, the towers' walls among them.
var solids: Array[Rect2] = []
## The rects of the rooms of every tower but the house.
var rooms: Array[Rect2] = []
## The house's rect (a lone house's: its rooms' bounds).
var house := Rect2()
## The district's rect.
var bounds := Rect2()


## The ground of `site` (a district's root, or a lone house or hand-built layout; null: neither).
## `holes` are the footprints of what stands solid under it (closed WORLD-space polygons:
## Navigation's `furniture_holes`) and `margin` what each was grown by (`OBSTACLE_MARGIN`); only a
## district's streets have any.
static func of(site: Node2D, holes: Array, margin: float) -> CivilianGround:
	var ground := CivilianGround.new()
	var graph := DistrictWalkways.of(site)
	ground.nodes = graph["nodes"]
	ground.neighbours.assign(graph["neighbours"])
	ground.blocks = graph["blocks"]
	var towers := DistrictReads.get_towers(site)
	var rect_of := func(record: Dictionary) -> Rect2: return record["rect"]
	ground.buildings.assign(towers.map(rect_of))
	ground.lots.assign(DistrictReads.get_lots(site).map(rect_of))
	ground.solids.assign(_solids_of(towers, holes, margin))
	ground._take_house(site, towers)
	ground.bounds = WorldGen.district_bounds(site)
	return ground


## What is solid on the streets round `towers`: the rects of those of `holes` that no tower's rooms
## hold, and each tower's wall, which is no furniture, grown by `margin` as a hole is. None with no
## towers.
static func _solids_of(towers: Array, holes: Array, margin: float) -> Array:
	var out: Array = []
	if towers.is_empty():
		return out
	for hole: PackedVector2Array in holes:
		var rect := Rect2(hole[0], Vector2.ZERO)
		for point in hole:
			rect = rect.expand(point)
		if not towers.any(
				func(tower: Dictionary) -> bool: return (tower["rect"] as Rect2).encloses(rect)):
			out.append(rect)
	for tower: Dictionary in towers:
		var past: float = tower["wall"] * 0.5 + margin
		out.append((tower["rect"] as Rect2).grow(past))
	return out


## Take the house of `site` and, to hide in, the rooms of every other tower of `towers`. A lone
## house is the house, though it stands among no towers.
func _take_house(site: Node2D, towers: Array) -> void:
	var of_house := WorldGen.house_of(site)
	for tower: Dictionary in towers:
		if tower["node"] == of_house:
			house = tower["rect"]
		else:
			for room: Dictionary in WorldGen.get_rooms(tower["node"]):
				rooms.append(room["rect"])
	if towers.is_empty() and not WorldGen.get_rooms(site).is_empty():
		house = WorldGen.bounds(WorldGen.get_rooms(site))
