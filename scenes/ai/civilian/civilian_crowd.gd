extends RefCounted
## AI domain: the characters about a point, for the civilians that look for who is in their way
## (`civilian_steer.gd`, `civilian_dash.gd`). A district holds over a hundred characters and most of
## its civilians look often, so the group `characters` is sorted by where each stood, once a physics
## frame for them all (and again when the group's size changes), and a look reads the few about it.
## A look reaches `DRIFT` further than asked and the reader tests each body as it stands, which is
## what a pass over the whole group finds, in the group's order, as long as no body moves more than
## `DRIFT` after the frame's sort and none is added in a frame another leaves. A look can miss a
## body that does either, and the bend holds what it saw for `civilian_steer.gd`'s `LOOK_EVERY`
## (3) frames, the dash for 1. A civilian that leaves a match is only queued free
## (`MatchCivilians.leave`), so none leaves in the frame's physics pass and a joiner is seen.

## How much further than the reach asked a look reads (px). A run is under 5 px a physics frame; a
## body a vehicle strikes can move about 30.
const DRIFT := 24.0
## The group every domain finds the world's characters by (interface 7).
const GROUP := &"characters"

## The physics frame and the tree the sort was taken in.
static var _frame := -1
static var _tree := 0
## The group as it was sorted, in its own order.
static var _all: Array = []
## `Vector2(x, index in _all)` of each, least x first, and the y of each by that index.
static var _by_x := PackedVector2Array()
static var _y := PackedFloat32Array()


## Every character that may be within `reach` px of `of` along both axes now, in the group's order:
## `of` itself and the dead among them, and some further off.
static func near(of: Node2D, reach: float) -> Array:
	_sort(of.get_tree())
	var here := of.global_position
	var wide := reach + DRIFT
	var found := PackedInt32Array()
	var i := _by_x.bsearch(Vector2(here.x - wide, -1.0))
	while i < _by_x.size() and _by_x[i].x <= here.x + wide:
		var index := int(_by_x[i].y)
		if absf(_y[index] - here.y) <= wide:
			found.append(index)
		i += 1
	found.sort()
	var out: Array = []
	for index in found:
		# Untyped: one freed since the sort must not hit a typed assignment.
		var other = _all[index]
		if is_instance_valid(other) and other.is_inside_tree():
			out.append(other)
	return out


## Sort the characters of `tree`, unless that stands for this physics frame.
static func _sort(tree: SceneTree) -> void:
	var frame := Engine.get_physics_frames()
	if (frame == _frame
			and tree.get_instance_id() == _tree
			and tree.get_node_count_in_group(GROUP) == _all.size()):
		return
	_frame = frame
	_tree = tree.get_instance_id()
	_all = tree.get_nodes_in_group(GROUP)
	_by_x.resize(_all.size())
	_y.resize(_all.size())
	for index in _all.size():
		var at: Vector2 = (_all[index] as Node2D).global_position
		_by_x[index] = Vector2(at.x, index)
		_y[index] = at.y
	_by_x.sort()
