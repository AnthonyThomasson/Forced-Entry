class_name NavVehicles extends RefCounted
## Navigation domain: the vehicles that stand still long enough to be holes in the maps, found by
## the group `vehicles` under the world (the house's parent, where the characters stand too; nothing
## of Vehicles imported: `still_for()` is read duck-typed, interface 19). A moving one, however
## slow, is none. The instance holds what `NavWorld.stopped_vehicles` last told and its version.

## How long (game s) a vehicle has stood still before it is carved (one placed at rest has stood
## still from the start).
static var stop_time := 1.0

## What was last told (`NavWorld.stopped_vehicles`), and the physics frame it was read on.
var _told: Dictionary = { "outlines": [], "version": 0 }
var _frame := -1


## The footprints of the stopped vehicles standing under `root`, each a closed WORLD-space polygon
## grown as a piece's is (`NavHoles.hull_of`), as they stand now; none for one with no twin yet.
static func holes(root: Node) -> Array:
	var out: Array = []
	if root == null or not root.is_inside_tree():
		return out
	for node in root.get_tree().get_nodes_in_group(&"vehicles"):
		if (node.get_parent() != root
				or not node.has_method(&"still_for")
				or node.call(&"still_for") < stop_time):
			continue
		var hull := NavHoles.hull_of(node as Node2D)
		if not hull.is_empty():
			out.append(hull)
	return out


## `{ outlines, version }` of the vehicles under `root`, read once a physics frame. A new one, its
## version one higher, only when the outlines are no longer the same holes (`NavSettle`).
func told(root: Node) -> Dictionary:
	if Engine.get_physics_frames() != _frame:
		_frame = Engine.get_physics_frames()
		var now := NavVehicles.holes(root)
		if not NavSettle.same_holes(_told["outlines"], now):
			_told = { "outlines": now, "version": int(_told["version"]) + 1 }
	return _told
