class_name NavVehicles extends RefCounted
## Navigation domain: the vehicles that stand still long enough to be holes in the maps, found by
## the group `vehicles` under the world (the house's parent, where the characters stand too; nothing
## of Vehicles imported: `still_for()` and `rested` are read duck-typed, interface 19). A moving
## one, however slow, is none. The instance holds what `NavWorld.stopped_vehicles` last told and its
## version, and reads the outlines again only when they may have changed.

## How long (game s) a vehicle has stood still before it is carved (one placed at rest has stood
## still from the start).
static var stop_time := 1.0
## How many times `told` read the vehicles' outlines, since the start: for the tests.
static var reads := 0

## What was last told (`NavWorld.stopped_vehicles`), and the physics frame it was asked on.
var _told: Dictionary = { "outlines": [], "version": 0 }
var _frame := -1
## The vehicles the outlines were last read off (instance ids) and the `stop_time` they were judged
## by; and whether they may differ since: one was not listed, has come to rest or left the tree.
var _read_of: Array = []
var _judged_by := 0.0
var _unsettled := true


## The footprints of the stopped vehicles standing under `root`, each a closed WORLD-space polygon
## grown as a piece's is (`NavHoles.hull_of`), as they stand now; none for one with no twin yet.
static func holes(root: Node) -> Array:
	return _outlines(_under(root))


## `{ outlines, version }` of the vehicles under `root`, looked at once a physics frame. A new one,
## its version one higher, only when the outlines are no longer the same holes (`NavSettle`).
func told(root: Node) -> Dictionary:
	if Engine.get_physics_frames() == _frame:
		return _told
	_frame = Engine.get_physics_frames()
	var vehicles := NavVehicles._under(root)
	var ids := vehicles.map(func(v: Node) -> int: return v.get_instance_id())
	if not _may_differ(vehicles, ids):
		return _told
	StaticLedger.on_restore(reset_counts)
	reads += 1
	var now := NavVehicles._outlines(vehicles)
	_read_of = ids
	_judged_by = stop_time
	# One not listed is under way, has not stood long enough or has no twin yet.
	_unsettled = now.size() < vehicles.size()
	for vehicle: Node in vehicles:
		if not vehicle.is_connected(&"rested", _unsettle):
			vehicle.connect(&"rested", _unsettle)
			# One taken out and put back between two asks has the same id and may stand elsewhere.
			vehicle.tree_exiting.connect(_unsettle)
	if not NavSettle.same_holes(_told["outlines"], now):
		_told = { "outlines": now, "version": int(_told["version"]) + 1 }
	return _told


## Set `reads` back to 0. Each bump registers it with the `StaticLedger`.
static func reset_counts() -> void:
	reads = 0


## The vehicles standing under `root`.
static func _under(root: Node) -> Array:
	if root == null or not root.is_inside_tree():
		return []
	return root.get_tree().get_nodes_in_group(&"vehicles").filter(
		func(node: Node) -> bool:
			return node.get_parent() == root and node.has_method(&"still_for"),
	)


## The footprints of those of `vehicles` that have stood `stop_time`.
static func _outlines(vehicles: Array) -> Array:
	var out: Array = []
	for node: Node2D in vehicles:
		if node.call(&"still_for") < stop_time:
			continue
		var hull := NavHoles.hull_of(node)
		if not hull.is_empty():
			out.append(hull)
	return out


## Whether the outlines of `vehicles` (`ids`: theirs) may differ from the last read: one joined or
## left, one was not listed, has come to rest or left the tree since, `stop_time` changed, or one is
## at work (its physics processing is on: under way, woken, its engine on or a door moving).
func _may_differ(vehicles: Array, ids: Array) -> bool:
	if _unsettled or stop_time != _judged_by or ids != _read_of:
		return true
	return vehicles.any(func(v: Node) -> bool: return v.is_physics_processing())


## A vehicle has come to rest (`rested`) or is leaving the tree: it may stand elsewhere than at the
## last read.
func _unsettle() -> void:
	_unsettled = true
