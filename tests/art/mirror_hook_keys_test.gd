extends GameTest
## The mesh hook (#193, interface 27): a domain registers a builder with the carrier for a kind
## (`MeshKinds.FURNITURE`) or for a finer key (`MeshKinds.furniture_key("table")`, the `ObjectArt`
## id: the finer key wins, the kind answers the rest), for the floors (`MeshKinds.FLOOR` or
## `floor_key(art)`), and with the follower for a group that is not a physics body (`track_group`
## before `follow()`). A body no builder answers is shown by nothing. The follower's `track` and
## `track_group` rules are `mesh_follower_test`'s.

const WallProbe := preload("res://tests/_art/art_wall_probe.gd")
const TABLE_AT := Vector2(260, 180)
const CHAIR_AT := Vector2(520, 300)
const ArtKinds := preload("res://tests/_art/art_kinds.gd")


func describe() -> Dictionary:
	return {
		"name": "The mesh hook takes a finer key, the floors and a group tracked before follow",
		"description": "A builder for a table's own key wins over the furniture kind's; a floor "
			+ "builder places the floor's own mesh at its corner; a group tracked before "
			+ "`follow()` finds the nodes already in the world.",
		"tags": ["mirror", "3d", "render"],
		"timeout": 12.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 500))
	s.object(&"table", "table", TABLE_AT)
	s.object(&"chair", "armchair", CHAIR_AT)
	s.actor(&"a", &"puppet", Vector2(120, 400))
	s.set_static(RenderConfig, &"unit", 1.0)


func run(t: TestContext) -> void:
	await t.frames(5)
	var mirror := _mirror(t)
	mirror.registry.builders[&"furniture:table"] = func(_body: Node2D) -> Node3D:
		return _named("TableMesh")
	mirror.registry.builders[MeshKinds.FURNITURE] = func(_body: Node2D) -> Node3D:
		return _named("KindMesh")
	mirror.registry.builders[MeshKinds.FLOOR] = func(_floor: Node2D) -> Node3D:
		return _named("FloorMesh")
	mirror.carry(t.world)
	await t.frames(3)
	_check_keys(t, mirror)
	_check_floor(t, mirror)
	await _check_group_before_follow(t)
	await _check_key_is_for_furniture(t)


func _mirror(t: TestContext) -> MeshCarrier:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	ArtKinds.register(mirror.registry)
	view.add_child(mirror)
	return mirror


func _follower(t: TestContext) -> MeshFollower:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var follower := MeshFollower.new()
	view.add_child(follower)
	return follower


## What shows `node` by a follower: its one mesh, or nothing.
func _meshes(follower: MeshFollower, node: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var mesh := follower.mesh_of(node)
	if mesh != null:
		out.append(mesh)
	return out


func _label(node: Node) -> String:
	return node.get_meta(&"label", "")


func _named(label: String) -> Node3D:
	var node := Node3D.new()
	node.set_meta(&"label", label)  # a name would be changed when two siblings share it
	return node


## The table is shown by its own key's mesh, the armchair by the kind's, a character by its proxy.
func _check_keys(t: TestContext, mirror: MeshCarrier) -> void:
	var table := mirror.proxies_of(t.object(&"table"))
	var chair := mirror.proxies_of(t.object(&"chair"))
	t.check(
		table.size() == 1 and _label(table[0]) == "TableMesh",
		"a table is shown by the builder of its own key, not the furniture kind's",
	)
	t.check(
		chair.size() == 1 and _label(chair[0]) == "KindMesh",
		"an armchair, with no key of its own, is shown by the furniture kind's builder",
	)
	var person := mirror.proxies_of(t.actor(&"a"))
	t.check(
		person.is_empty(),
		"a kind no builder answers is shown by nothing (no stand-in)",
	)


## A floor's builder gives its mesh, standing at the floor's corner (the floor's own origin).
func _check_floor(t: TestContext, mirror: MeshCarrier) -> void:
	var floors := t.world.get_tree().get_nodes_in_group(&"floors")
	if not t.require(not floors.is_empty(), "premise: the arena has a floor"):
		return
	var shown := mirror.proxies_of(floors[0])
	if not t.require(
			shown.size() == 1 and _label(shown[0]) == "FloorMesh",
			"the floor is shown by its builder",
	):
		return
	var corner := (floors[0] as Node2D).global_position
	t.expect_near(
		shown[0].global_position.x,
		corner.x,
		0.5,
		"the floor's mesh is at its corner (x)",
	)
	t.expect_near(
		shown[0].global_position.z,
		corner.y,
		0.5,
		"the floor's mesh is at its corner (z)",
	)


## `track_group` called before `follow()` finds the group's nodes that are already in the world.
func _check_group_before_follow(t: TestContext) -> void:
	var there := Node2D.new()
	there.add_to_group(&"mesh_probe_before")
	t.world.add_child(there)
	there.global_position = Vector2(60, 60)
	var body := WallProbe.new()  # a plan handle of the group too: shown by the builder, once
	body.add_to_group(&"mesh_probe_before")
	t.world.add_child(body)
	body.global_position = Vector2(700, 460)
	var mirror := _follower(t)
	var built: Array[int] = [0]
	mirror.track_group(&"mesh_probe_before", func(_n: Node2D) -> Node3D:
		built[0] += 1
		return _named("EarlyMesh")
	)
	mirror.follow(t.world)
	await t.frames(3)
	t.expect_eq(built[0], 2, "each node of the group is built once (the node and the body)")
	var own := _meshes(mirror, there)
	t.check(
		own.size() == 1 and _label(own[0]) == "EarlyMesh",
		"a node already in the group when the follower starts is tracked",
	)
	body.queue_free()


## The finer key is for furniture and floors alone: a wall that carries a `look.art` of "table" is
## shown by the wall kind's builder, though one for the table's own key is there too.
func _check_key_is_for_furniture(t: TestContext) -> void:
	var wall := WallProbe.new()
	t.world.add_child(wall)
	wall.global_position = Vector2(400, 60)
	var mirror := _mirror(t)
	mirror.registry.builders[&"furniture:table"] = func(_b: Node2D) -> Node3D:
		return _named("TableMesh")
	mirror.registry.builders[MeshKinds.WALL] = func(_b: Node2D) -> Node3D:
		return _named("WallMesh")
	mirror.carry(t.world)
	await t.frames(3)
	var own := mirror.proxies_of(wall)
	t.expect_eq(
		own.map(_label), ["WallMesh"],
		"a wall is shown by the wall's builder, not by the furniture art id it carries",
	)
	wall.queue_free()
