extends GameTest
## The mirror decides from the registry alone (#315, interface 27): a made-up kind, claimed by no
## game domain, is shown by every rule its `BodyKind` states (finer key, turn, seen-first, reach,
## riding, death, movable), a follower's group may be given a kind too, and a body no kind claims
## gets no mesh, whatever it looks like.

const Gizmo := preload("res://tests/_art/art_gizmo_probe.gd")
const ProbeTwins := preload("res://tests/_art/art_probe_twins.gd")
const PlanProbe := preload("res://tests/_general/plan_probe.gd")
## The area the view shows: left of x 300. A thing at `NEAR` is 150 px outside it, past the default
## reach (60 px) and within the gizmo's (200 px).
const AREA := Rect2(0, 0, 300, 500)
const INSIDE := Vector2(150, 250)
const NEAR := Vector2(450, 250)
const FAR := Vector2(750, 250)


func describe() -> Dictionary:
	return {
		"name": "The mirror obeys a made-up kind's registered rules",
		"description": "A kind registered by a test is shown, hidden, turned and followed as it "
			+ "states; a body no kind claims gets no mesh and no error.",
		"tags": ["mirror", "3d", "render", "registry"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.set_static(RenderConfig, &"unit", 1.0)


func run(t: TestContext) -> void:
	t.world.find_child("Arena Walls", true, false).free()  # only the bodies below are mirrored
	ProbeTwins.install(t.world)
	var mirror := _mirror(t)
	var gizmo := _gizmo(t, FAR)
	var red := _gizmo(t, FAR + Vector2(0, 100))
	red.finer = &"gizmo:red"
	_handle(t, &"slab", FAR + Vector2(0, -100))
	var post := _handle(t, &"post", FAR + Vector2(0, -200))
	var strays := _strays(t)
	mirror.carry(t.world)
	await t.frames(3)
	_check_claims(t, mirror, gizmo, red, strays)
	_check_movable(t, mirror)
	await _check_turn(t, mirror, gizmo)
	await _check_view(t, mirror, gizmo, post)
	await _check_ride_and_death(t, mirror, gizmo)
	await _check_follower(t)
	SeenArea.clear()


## A mirror whose registry holds three kinds of the test's own, "gizmo", "slab" (it cannot move)
## and "post" (a mover of the default rules), and builders under the game's kind names too, which no
## kind here claims anything for.
func _mirror(t: TestContext) -> MeshCarrier:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	var gizmo := BodyKind.new(&"gizmo", func(body: Node) -> bool: return body is Gizmo)
	gizmo.finer_key = func(body: Node) -> StringName: return body.finer
	gizmo.turns = true
	gizmo.seen_first = true
	gizmo.reach = func() -> float: return 200.0
	gizmo.rides = func(body: Node) -> bool: return body.riding
	gizmo.death_signal = func(body: Node) -> Signal: return body.died
	mirror.registry.add(gizmo)
	var slab := BodyKind.new(&"slab", func(body: Node) -> bool: return body.has_meta(&"slab"))
	slab.movable = false
	mirror.registry.add(slab)
	var post := BodyKind.new(&"post", func(body: Node) -> bool: return body.has_meta(&"post"))
	mirror.registry.add(post)
	var keys: Array[StringName] = [
		&"gizmo", &"gizmo:red", &"slab", &"post", MeshKinds.FURNITURE, MeshKinds.WALL,
		MeshKinds.CHARACTER, MeshKinds.VEHICLE, MeshKinds.DOOR, MeshKinds.FLOOR,
	]
	for key: StringName in keys:
		mirror.registry.builders[key] = _builder.bind(key)
	return mirror


func _builder(_body: Node2D, key: StringName) -> Node3D:
	var node := Node3D.new()
	node.set_meta(&"key", key)
	return node


func _gizmo(t: TestContext, at: Vector2) -> Gizmo:
	var body := Gizmo.new()
	body.position = at
	t.world.add_child(body)
	return body


## A bare handle the kind named `mark` claims.
func _handle(t: TestContext, mark: StringName, at: Vector2) -> Node2D:
	var body := PlanProbe.handle()
	body.set_meta(mark, true)
	body.position = at
	t.world.add_child(body)
	return body


## Bodies that look like the game's kinds and are claimed by none: a bare handle, and handles in the
## groups the game's domains put their bodies in.
func _strays(t: TestContext) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var groups: Array[StringName] = [
		&"", &"characters", &"vehicles", &"doors", TwinSpace.WALLS, TwinSpace.PIECES,
	]
	for group: StringName in groups:
		var body := PlanProbe.handle()
		if group != &"":
			body.add_to_group(group)
		body.position = Vector2(100 + out.size() * 40, 400)
		t.world.add_child(body)
		out.append(body)
	return out


func _key_of(mirror: MeshCarrier, body: Node) -> StringName:
	var mesh := mirror.mesh_of(body)
	return mesh.get_meta(&"key") if mesh != null else &"none"


func _check_claims(
	t: TestContext, mirror: MeshCarrier, gizmo: Node, red: Node, strays: Array[Node2D]
) -> void:
	t.expect_eq(_key_of(mirror, gizmo), &"gizmo", "a claimed body is shown by its kind's builder")
	t.expect_eq(_key_of(mirror, red), &"gizmo:red", "a builder under its finer key wins")
	for stray: Node2D in strays:
		t.expect_eq(
			_key_of(mirror, stray), &"none",
			"a body no kind claims has no mesh (groups %s)" % str(stray.get_groups()),
		)


## The two gizmos and the post are looked at; the slab, which cannot move and shows, is not.
func _check_movable(t: TestContext, mirror: MeshCarrier) -> void:
	mirror.update()
	t.expect_eq(mirror.followed, 3, "the meshes of a kind that cannot move are left alone")


## A kind that turns holds the 2D body's turn on its mesh.
func _check_turn(t: TestContext, mirror: MeshCarrier, gizmo: Node2D) -> void:
	gizmo.rotation = 1.0
	await t.frames(2)
	var want := Basis(Vector3.UP, -1.0)
	t.check(
		mirror.mesh_of(gizmo).global_basis.is_equal_approx(want),
		"the mesh is turned with the 2D body",
	)


## Seen-first and the reach, with a view that shows `AREA`.
func _check_view(t: TestContext, mirror: MeshCarrier, gizmo: Node2D, post: Node2D) -> void:
	var corners := PackedVector2Array([
		AREA.position, Vector2(AREA.end.x, 0), AREA.end, Vector2(0, AREA.end.y),
	])
	SeenArea.set_area([corners], AREA)
	mirror.update()
	t.check(not mirror.mesh_of(gizmo).visible, "a seen-first kind is hidden until reached")
	t.check(mirror.mesh_of(post).visible, "a kind that is not seen-first is shown")
	await _move(t, gizmo, INSIDE)
	ViewLayers.set_moving(gizmo, true)
	await t.frames(2)
	t.check(mirror.mesh_of(gizmo).visible, "reached, it is shown")
	await _move(t, gizmo, NEAR)
	t.check(mirror.mesh_of(gizmo).visible, "a mover within its kind's reach of the area is shown")
	ViewLayers.set_moving(post, true)
	await _move(t, post, NEAR)
	t.check(not mirror.mesh_of(post).visible, "one of the default reach is hidden there")
	SeenArea.clear()
	await t.frames(2)
	t.check(mirror.mesh_of(post).visible, "and shown once the view lifts")


## Put `body`, a bare handle with no leader, and its twin at `at`, and let the mirror see it.
func _move(t: TestContext, body: Node2D, at: Vector2) -> void:
	body.position = at
	(TwinSpace.twin_for(body) as Node3D).transform = PlanSpace.lift_transform(body.global_transform)
	await t.frames(2)


func _check_ride_and_death(t: TestContext, mirror: MeshCarrier, gizmo: Gizmo) -> void:
	gizmo.riding = true
	await t.frames(2)
	t.check(not mirror.mesh_of(gizmo).visible, "a body its kind says rides is hidden")
	gizmo.riding = false
	await t.frames(2)
	t.check(mirror.mesh_of(gizmo).visible, "and shown once it is off")
	gizmo.died.emit()
	await t.frames(2)
	t.check(not mirror.mesh_of(gizmo).visible, "its kind's death signal hides its mesh")


## A follower's group given a seen-first kind is held back; one given none is shown.
func _check_follower(t: TestContext) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var follower := MeshFollower.new()
	view.add_child(follower)
	var kind := BodyKind.new()
	kind.seen_first = true
	follower.track_group(&"held_back", func(_n: Node2D) -> Node3D: return Node3D.new(), kind)
	follower.track_group(&"plain", func(_n: Node2D) -> Node3D: return Node3D.new())
	SeenArea.set_area(
		[PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(0, 10)])], Rect2(0, 0, 10, 10)
	)
	var held := Node2D.new()
	held.add_to_group(&"held_back")
	var plain := Node2D.new()
	plain.add_to_group(&"plain")
	for node: Node2D in [held, plain]:
		node.position = FAR
		t.world.add_child(node)
	follower.follow(t.world)
	await t.frames(3)
	t.check(not follower.mesh_of(held).visible, "a group given a seen-first kind is held back")
	t.check(follower.mesh_of(plain).visible, "a group given no kind has the default rules")
	follower.remirror(held)
	t.check(not follower.mesh_of(held).visible, "built again, it keeps its kind")
