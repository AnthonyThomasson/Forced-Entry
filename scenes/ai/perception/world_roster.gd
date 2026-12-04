extends RefCounted
## AI perception: the characters under one world root, gathered once a physics frame and shared by
## every perception (`perception_sight.gd`): the group `characters` filtered to the root, in tree
## order, and of those the ones sight takes note of, all but the civilians, who are most of a
## district's. Both lists are shared: a reader skips what is freed since and never edits them.

const AgentHostility := preload("res://scenes/ai/perception/agent_hostility.gd")

## The root and physics frame the lists were gathered for.
static var _root: Node = null
static var _frame := -1
## Every character under it, and those of them that are no civilian.
static var everyone: Array = []
static var watched: Array = []


## Gather the lists under `root`, `of`'s world, unless they stand for it this physics frame; true
## when they were gathered anew.
static func gather(of: Node, root: Node) -> bool:
	var frame := Engine.get_physics_frames()
	if root == _root and frame == _frame:
		return false
	_root = root
	_frame = frame
	everyone = []
	watched = []
	for character in of.get_tree().get_nodes_in_group(&"characters"):
		if root.is_ancestor_of(character):
			everyone.append(character)
			if not AgentHostility.is_civilian_body(character):
				watched.append(character)
	return true
