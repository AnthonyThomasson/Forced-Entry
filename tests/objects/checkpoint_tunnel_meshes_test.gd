extends GameTest
## Ticket #344: the far end, sign and floodlights are shown by meshes: a dark roof and the concrete
## portal over the whole mouth, the words "DISTRICT EXIT" reading upright (not mirrored, not
## turned) at all four sides of the district, "DISTRICT" north of "EXIT", checkpoints of one shape
## sharing their meshes. Real records, all eight places.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
## The mock-up's roof lies this high (px).
const ROOF := 112.0
## The mock-up's beam over the mouth spans these depths (px, from the mouth's line, + to the city),
## and its rust ledge ends here behind it.
const BEAM := Vector2(-22.0, 2.0)
const LEDGE := -34.0
## The mock-up's roof runs this far (px) past the tunnel's closed end.
const PAST := 100.0
## The camera's pitch (degrees) and a street wall's height (px).
const PITCH := 80.0
const WALL := 96.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's tunnel, sign and floodlights show, upright and shared",
		"description": "At all eight places the roof mesh covers the tunnel, the sign's words read "
			+ "upright and unmirrored and equal checkpoints share meshes.",
		"tags": ["checkpoint", "mirror", "3d", "render", "sign", "tunnel"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.set_static(WorldGenCheckpointConfig, &"count", 8)
	s.set_static(RenderConfig, &"unit", 1.0)


func run(t: TestContext) -> void:
	await t.frames(3)
	var records := Tunnel.records()
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	ObjectMeshes.register(mirror.registry)
	mirror.carry(t.world)
	var checkpoints: Array = []
	for record: Dictionary in records:
		checkpoints.append(CheckpointFactory.spawn(record, t.world.house))
	await t.frames(4)
	if not t.require(checkpoints.size() == 8, "eight checkpoints are built"):
		return
	for i in checkpoints.size():
		var name := "place %d" % records[i]["place"]
		_check_roof(t, mirror, records[i], Tunnel.pieces(checkpoints[i], &"roof"))
		_check_shades(t, name, mirror, records[i], checkpoints[i])
		_check_words(t, name, mirror, checkpoints[i])
		_check_shown(t, name, mirror, checkpoints[i])
		_check_exit_words(t, name, mirror, records[i], checkpoints[i])
		_check_unhidden(t, name, mirror, records[i], checkpoints[i])
		_check_inside(t, name, mirror, records[i], checkpoints[i])
	_check_shared(t, mirror, records, checkpoints)


## Every piece is shown by a mesh of its own.
func _check_shown(t: TestContext, name: String, mirror: MeshCarrier, checkpoint: Node) -> void:
	for piece: Node2D in Tunnel.pieces(checkpoint as Checkpoint):
		t.check(mirror.mesh_of(piece) != null, "%s: its %s is shown" % [name, piece.part])


## A roof at its height lies over every sampled spot of the tunnel.
func _check_roof(t: TestContext, mirror: MeshCarrier, record: Dictionary, pieces: Array) -> void:
	var raised: Array = []
	var far := INF
	for piece: Node2D in pieces:
		for part: MeshInstance3D in _parts(mirror, piece):
			var faces := _faces(part)
			for i in range(0, faces.size(), 3):
				var corners := faces.slice(i, i + 3)
				if corners.all(func(p: Vector3) -> bool: return p.y >= ROOF - 0.01):
					raised.append_array(corners)
			for p: Vector3 in faces:
				far = minf(far, Tunnel.own(record, Vector2(p.x, p.z)).y)
	t.check(
		absf(far - (record["end_y"] - PAST)) < 0.5,
		"place %d: the roof runs %d px past the closed end (%.0f)"
				% [record["place"], PAST, record["end_y"] - far],
	)
	var bare := 0
	# Off the middle by a little: a spot on a face's diagonal is in neither of its triangles.
	for x: float in [record["left"] + 4.0, 0.7, record["right"] - 4.0]:
		var y: float = record["mouth_y"] - 30.0
		while y > record["end_y"]:
			if not _lit_at(raised, Tunnel.at(record, x, y)):
				bare += 1
			y -= 60.0
	t.check(bare == 0, "place %d: the roof mesh covers the tunnel (%d spots bare)"
			% [record["place"], bare])


## Every mesh node `piece` is shown by.
func _parts(mirror: MeshCarrier, piece: Node2D) -> Array:
	return mirror.mesh_of(piece).find_children("*", "MeshInstance3D", true, false)


## The dark spilling from the mouth: three flat patches on the ground across the middle of the
## opening, each smaller than the last, the widest as wide as the opening.
func _check_shades(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	record: Dictionary,
	checkpoint: Checkpoint,
) -> void:
	var shown := mirror.mesh_of(Tunnel.pieces(checkpoint, &"portal")[0])
	var wide := INF
	for i in 3:
		var shade := shown.find_child("Shade%d" % i, true, false) as MeshInstance3D
		if not t.check(shade != null, "%s: the mouth has dark patch %d" % [name, i]):
			return
		var box := _box(_faces(shade))
		var middle := Tunnel.own(record, Vector2(box.get_center().x, box.get_center().z))
		var centre: float = (record["left"] + record["right"]) * 0.5
		t.check(
			absf(middle.x - centre) < 1.0 and absf(middle.y - record["mouth_y"]) < 10.0,
			"%s: patch %d lies at the mouth (%v)" % [name, i, middle],
		)
		t.check(
			box.end.y < 3.0 and box.size.y < 0.1,
			"%s: patch %d is flat on the ground" % [name, i],
		)
		var across := Tunnel.own(record, record["frame"].origin + Vector2(box.size.x, box.size.z))
		var span := maxf(box.size.x, box.size.z)
		t.check(span < wide, "%s: patch %d is the smaller (%.0f, %v)" % [name, i, span, across])
		if i == 0:
			t.check(
				box.size.x >= record["right"] - record["left"] - 1.0
						or box.size.z >= record["right"] - record["left"] - 1.0,
				"%s: the widest patch spans the opening (%.0f)" % [name, span],
			)
		wide = span


## "DISTRICT" lies north of "EXIT", both spelled out west to east, lying flat on the board.
func _check_words(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	checkpoint: Checkpoint,
) -> void:
	var signs := Tunnel.pieces(checkpoint, &"sign")
	if not t.check(signs.size() == 1, "%s has one sign" % name):
		return
	var shown := mirror.mesh_of(signs[0])
	var district := shown.find_child("DistrictWords", true, false) as MeshInstance3D
	var exit := shown.find_child("ExitWords", true, false) as MeshInstance3D
	if not t.check(district != null and exit != null, "%s: the sign says both words" % name):
		return
	var north := _mean(_faces(district)).z
	t.check(north < _mean(_faces(exit)).z - 4.0, "%s: DISTRICT is north of EXIT" % name)
	t.check(_reads(district, "DISTRICT"), "%s: the sign spells DISTRICT, unmirrored" % name)
	t.check(_reads(exit, "EXIT"), "%s: the sign spells EXIT, unmirrored" % name)
	for word: MeshInstance3D in [district, exit]:
		t.check(_flat(word), "%s: %s lies flat, no side to cut it" % [name, word.name])


## Whether the triangles of `node`'s mesh, seen from straight above (the camera as it starts),
## light exactly the pixels of `text` in the pixel font, west to east and north to south.
func _reads(node: MeshInstance3D, text: String) -> bool:
	var faces := _faces(node)
	var cells := {}
	var most := Vector2.ZERO
	for cell: Vector2 in FurnitureGlyphs.pixels(text):
		cells[Vector2i(cell)] = true
		most = most.max(cell)
	var box := _box(faces)
	var step := Vector2(box.size.x, box.size.z) / (most + Vector2.ONE)
	var corner := Vector2(box.position.x, box.position.z)
	for y in int(most.y) + 1:
		for x in int(most.x) + 1:
			var at := corner + (Vector2(x, y) + Vector2(0.5, 0.5)) * step
			if _lit_at(faces, at) != cells.has(Vector2i(x, y)):
				return false
	return true


## Whether a triangle of `faces` (three corners each) lies over plan point `at`.
func _lit_at(faces: Array, at: Vector2) -> bool:
	for i in range(0, faces.size(), 3):
		var corners := faces.slice(i, i + 3).map(
			func(p: Vector3) -> Vector2: return Vector2(p.x, p.z)
		)
		if Geometry2D.point_is_inside_triangle(at, corners[0], corners[1], corners[2]):
			return true
	return false


## Whether every triangle of `node`'s mesh faces the one way or its opposite.
func _flat(node: MeshInstance3D) -> bool:
	var faces := _faces(node)
	var first := Plane(faces[0], faces[1], faces[2]).normal
	for i in range(3, faces.size(), 3):
		var normal := Plane(faces[i], faces[i + 1], faces[i + 2]).normal
		if absf(normal.dot(first)) < 0.99:
			return false
	return true


## "EXIT 07" on the roof lies wholly on the portal's beam or wholly behind its ledge, never across
## their edge.
func _check_exit_words(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	record: Dictionary,
	checkpoint: Checkpoint,
) -> void:
	var words := Tunnel.pieces(checkpoint, &"words")
	if not t.check(words.size() == 1, "%s says its exit number" % name):
		return
	var text := "EXIT %02d" % (int(record["place"]) + 1)
	var painted := _parts(mirror, words[0])[0] as MeshInstance3D
	t.check(_reads(painted, text), "%s: the roof spells %s, unmirrored" % [name, text])
	t.check(_flat(painted), "%s: %s lies flat" % [name, text])
	var near := -INF
	var far := INF
	for node: MeshInstance3D in _parts(mirror, words[0]):
		for p: Vector3 in _faces(node):
			var depth: float = Tunnel.own(record, Vector2(p.x, p.z)).y - record["mouth_y"]
			near = maxf(near, depth)
			far = minf(far, depth)
	t.check(
		(far >= BEAM.x and near <= BEAM.y) or near <= LEDGE,
		"%s: EXIT does not lie across the beam's edge (%.0f to %.0f)" % [name, far, near],
	)


## Seen from the camera at north, the side wall south of the sign or the column (at a district's
## east and west) hides none of it: every point of theirs is drawn above the wall top's far edge.
func _check_unhidden(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	record: Dictionary,
	checkpoint: Checkpoint,
) -> void:
	var stands := Tunnel.pieces(checkpoint, &"sign") + Tunnel.pieces(checkpoint, &"column")
	for wall: float in [record["left"], record["right"]]:
		var face := Tunnel.at(record, wall, 0.0)
		if face.y - Tunnel.at(record, 0.0, 0.0).y < 1.0:
			continue
		var top := face.y - WALL / tan(deg_to_rad(PITCH))
		for piece: Node2D in stands:
			if absf(Tunnel.own(record, piece.global_position).x - wall) > record["half"]:
				continue
			var hidden := _lowest(mirror, piece) - top
			t.check(hidden <= 0.0, "%s: the %s shows whole (%.1f px hidden)"
					% [name, piece.part, hidden])


## The sign, strips and all, and the column stay between the opening's wall faces: what reaches past
## one is cut off by the wall.
func _check_inside(
	t: TestContext,
	name: String,
	mirror: MeshCarrier,
	record: Dictionary,
	checkpoint: Checkpoint,
) -> void:
	for piece: Node2D in (
		Tunnel.pieces(checkpoint, &"sign") + Tunnel.pieces(checkpoint, &"column")
	):
		var out := 0.0
		for node: MeshInstance3D in _parts(mirror, piece):
			for p: Vector3 in _faces(node):
				var x := Tunnel.own(record, Vector2(p.x, p.z)).x
				out = maxf(out, maxf(record["left"] - x, x - record["right"]))
		t.check(
			out < 0.01,
			"%s: no part of the %s is in a wall (%.1f px)" % [name, piece.part, out],
		)


## How far down the picture (world y, px) the camera at north draws the lowest point of `piece`.
func _lowest(mirror: MeshCarrier, piece: Node2D) -> float:
	var lean := 1.0 / tan(deg_to_rad(PITCH))
	var low := -INF
	for node: MeshInstance3D in _parts(mirror, piece):
		for p: Vector3 in _faces(node):
			low = maxf(low, p.z - p.y * lean)
	return low


## The meshes of places alike in shape are the very same resources: the roof and the portal one
## a width of opening, the sign three (its board and two words), the column two, the floods a post
## and a lens for each side of the road, the three dark patches of the mouth one set for all.
func _check_shared(
	t: TestContext,
	mirror: MeshCarrier,
	records: Array,
	checkpoints: Array,
) -> void:
	var widths := {}
	for record: Dictionary in records:
		widths[Vector2(record["left"], record["right"])] = true
	var alike := widths.size()
	t.require(alike < 8, "premise: some openings are alike (%d widths)" % alike)
	var expected := {
		&"roof": alike, &"portal": alike + 3, &"sign": 3, &"column": 2, &"flood": 4, &"tube": 1,
	}
	for part: StringName in expected:
		var meshes := {}
		for checkpoint: Checkpoint in checkpoints:
			for piece: Node2D in Tunnel.pieces(checkpoint, part):
				_note(meshes, _parts(mirror, piece))
		t.check(
			meshes.size() == expected[part],
			"eight checkpoints share %d %s meshes (%d)" % [expected[part], part, meshes.size()],
		)


## Mark the mesh of each of `nodes` in `meshes`.
func _note(meshes: Dictionary, nodes: Array) -> void:
	for node: MeshInstance3D in nodes:
		meshes[node.mesh] = true


## The corners of the triangles of `node`'s mesh, three a triangle, in the world.
func _faces(node: MeshInstance3D) -> Array:
	var out: Array = []
	for p in node.mesh.get_faces():
		out.append(node.global_transform * p)
	return out


func _mean(points: Array) -> Vector3:
	var sum := Vector3.ZERO
	for p: Vector3 in points:
		sum += p
	return sum / maxi(points.size(), 1)


func _box(points: Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box
