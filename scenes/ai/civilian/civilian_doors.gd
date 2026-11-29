extends RefCounted
## AI domain: the house doors a civilian's way goes through (docs/civilians.md), read through the
## door contract (interface 24), duck-typed.

## A door open this share of its swing is no obstacle.
const OPEN := 0.9


## The standing doors across `route` that are not open.
static func shut_on(body: Node, route: PackedVector2Array) -> Array:
	var out: Array = []
	for door: Node2D in body.get_tree().get_nodes_in_group(&"doors"):
		if not is_open(door) and crossed_by(door, route):
			out.append(door)
	return out


## Whether `door` is in no one's way: knocked down, or all but open.
static func is_open(door: Node2D) -> bool:
	return door.is_down() or door.open_amount() >= OPEN


## Whether some segment of `route` crosses `door`'s doorway, jamb to jamb.
static func crossed_by(door: Node2D, route: PackedVector2Array) -> bool:
	var pose: Transform2D = door.leaf_pose(0.0)
	var half: Vector2 = pose.x * float(door.width) * 0.5
	for i in range(1, route.size()):
		if Geometry2D.segment_intersects_segment(
				route[i - 1], route[i], pose.origin - half, pose.origin + half) != null:
			return true
	return false
