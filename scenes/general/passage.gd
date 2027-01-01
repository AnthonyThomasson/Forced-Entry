class_name Passage
extends RefCounted
## General domain: who may pass a security checkpoint, one rule read by the arm and
## the gate that grant requests and by the bodies the unseen line stops. A **fighter** is any
## character not of the civilian faction. Duck-typed, so General names no Character or Vehicle
## class (as `Hittable` does).

## The group of the unseen lines: plan handles that answer `slab()` (the line's solid ground, a
## world polygon) and `beyond()` (that and the ground past it).
const LINES := &"unseen_lines"


## Whether `body` is a living civilian.
static func is_civilian(body: Variant) -> bool:
	return (_is_character(body) and body.get("faction") == Factions.CIVILIAN
			and not Hittable.is_down(body))


## Whether `body` is a character that is not of the civilian faction.
static func is_fighter(body: Variant) -> bool:
	return _is_character(body) and body.get("faction") != Factions.CIVILIAN


## Whether `body` is a vehicle a living civilian sits at the wheel of with no fighter aboard (a
## vehicle's seats, interface 19). A fighter is aboard from the moment it claims a seat until it is
## out; a driver drives only while sat in its own (`use.is_in_vehicle()`), not as it walks up,
## climbs in or gets out.
static func vehicle_may_pass(body: Variant) -> bool:
	if not (is_instance_valid(body) and body is Node and body.is_in_group(&"vehicles")):
		return false
	var driver: Variant = body.driver()
	if not (is_civilian(driver) and driver.use.is_in_vehicle()):
		return false
	for seat: Dictionary in body.seats():
		if is_fighter(seat["occupant"]):
			return false
	return true


## Whether the world polygon `outline` stands on an unseen line or past it.
static func on_or_past(tree: SceneTree, outline: PackedVector2Array) -> bool:
	for line in tree.get_nodes_in_group(LINES):
		if not Geometry2D.intersect_polygons(outline, line.beyond()).is_empty():
			return true
	return false


## Whether the world polygon `outline` overlaps an unseen line's solid body.
static func astride(tree: SceneTree, outline: PackedVector2Array) -> bool:
	for line in tree.get_nodes_in_group(LINES):
		if not Geometry2D.intersect_polygons(outline, line.slab()).is_empty():
			return true
	return false


## Whether a body of `radius` standing at `point` would stand on an unseen line or past it.
static func bars_point(tree: SceneTree, point: Vector2, radius: float) -> bool:
	var around := PackedVector2Array()
	for i in 8:
		around.append(point + Vector2.from_angle(TAU * i / 8.0) * radius)
	return on_or_past(tree, around)


## Whether `body` is a live node of the group `characters`.
static func _is_character(body: Variant) -> bool:
	return is_instance_valid(body) and body is Node and body.is_in_group(&"characters")
