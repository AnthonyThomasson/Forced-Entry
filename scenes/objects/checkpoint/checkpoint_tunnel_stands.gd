class_name CheckpointTunnelStands
## Objects domain (private to `CheckpointTunnel`): the posts of a checkpoint's sign, neon column and
## floodlights. Each stands where the record leaves it room: off the driving lanes, the walkers' way
## to the gate (`link.path`, so the sign may stand astride it, its board over their heads), the
## gate's sweep and the booth, inside the opening's wall faces.


## The sign, the column and the two floodlights of `record`, under `checkpoint`.
static func build(record: Dictionary, checkpoint: Checkpoint) -> void:
	_sign(record, checkpoint)
	_column(record, checkpoint)
	for side: float in [1.0, -1.0]:
		_flood(record, checkpoint, side)


## The sign on the booth's side: two posts under a tipped board that says "DISTRICT EXIT", and the
## sodium light over its face.
static func _sign(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointSignConfig
	var side: float = record["side"]
	var at := _sign_spot(record, side)
	var piece := CheckpointTunnel.upright_at(&"sign", at, record)
	piece.see_through = true
	for x: float in [-cfg.posts.x, cfg.posts.x]:
		piece.solids.append({ "at": Vector2(x, 0.0), "radius": cfg.posts.y, "base": 0.0,
				"top": cfg.posts.z })
	piece.lights = [light("sign", Vector2(0.0, CheckpointLampConfig.sign_light_front))]
	piece.shape = {
		"board": cfg.board, "height": cfg.board_height, "thickness": cfg.board_thickness,
		"lip": cfg.lip, "tilt": cfg.tilt, "post_half": cfg.posts.x, "post_radius": cfg.posts.y,
		"post_height": cfg.posts.z, "word_px": cfg.word_px,
		"green": CheckpointPaintConfig.green, "rust": CheckpointPaintConfig.rust,
		"steel": CheckpointPaintConfig.steel, "cream": CheckpointPaintConfig.cream,
		"sodium": CheckpointPaintConfig.sodium,
	}
	CheckpointTunnel.add(piece, checkpoint)


## The neon column by the other wall: a slim post and a tipped panel of brush strokes hung from it.
static func _column(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointSignConfig
	var side: float = -record["side"]
	var wall := _wall(record, side)
	var half := own_extent(record, cfg.column_panel).x * 0.5
	var x := minf(wall - cfg.column_in, wall - half - 1.0 - _out_from(record, side))
	var at := Vector2(side * x, _column_y(record, x - half))
	var piece := CheckpointTunnel.upright_at(&"column", at, record)
	piece.see_through = true
	piece.solids = [{ "at": Vector2(0.0, -2.0), "radius": cfg.posts.y, "base": 0.0,
			"top": cfg.column_post }]
	piece.shape = {
		"post": cfg.column_post, "post_radius": cfg.posts.y, "hang": cfg.column_hang,
		"panel": cfg.column_panel, "tilt": cfg.tilt, "steel": CheckpointPaintConfig.steel,
		"black": CheckpointPaintConfig.black, "cyan": CheckpointPaintConfig.cyan,
	}
	CheckpointTunnel.add(piece, checkpoint)


## Where the column stands along the road (own y), its panel's edge toward the road `inner` px
## from the lanes' middle: among the road edge's barriers when it clears them, else past the arm,
## where none stand.
static func _column_y(record: Dictionary, inner: float) -> float:
	var barriers := (float(record["half"]) + CheckpointHardwareConfig.road_clear
			+ CheckpointHardwareConfig.barrier_width)
	var from: Vector2 = CheckpointSignConfig.column_behind
	return record["arm_y"] + (from.x if inner >= barriers else from.y)


## The sodium floodlight on the `side` (1 the record's +x, -1 its -x) of the road, its arm reaching
## back over the pavement toward the road.
static func _flood(record: Dictionary, checkpoint: Checkpoint, side: float) -> void:
	var cfg := CheckpointLampConfig
	var booth: bool = side == signf(record["side"])
	var wall := _wall(record, side)
	var x := wall - cfg.wall_in
	if booth:
		var gate: Dictionary = record["gate"]
		var door := absf(gate["from"] + gate["to"]) * 0.5
		x = minf(maxf(x, door + CheckpointSignConfig.walk_clear + 1.0),
				wall - cfg.post_radius - 0.5)
	var behind := cfg.booth_side_behind if booth else cfg.other_side_behind
	var piece := CheckpointTunnel.piece_at(
		&"flood", Vector2(side * x, record["arm_y"] + behind), record
	)
	piece.see_through = true
	piece.solids = [{ "at": Vector2.ZERO, "radius": cfg.post_radius, "base": 0.0,
			"top": cfg.post_height }]
	var inward := -side
	piece.lights = [light("flood", Vector2(cfg.arm * inward, 0.0))]
	piece.shape = {
		"inward": inward, "post_radius": cfg.post_radius, "post_height": cfg.post_height,
		"arm": cfg.arm, "head": cfg.head, "lens": cfg.lens,
		"steel": CheckpointPaintConfig.steel, "rust": CheckpointPaintConfig.rust,
		"sodium": CheckpointPaintConfig.sodium,
	}
	CheckpointTunnel.add(piece, checkpoint)


## The declaration (interface 20) of the light `kind` of `CheckpointLampConfig.lights`, standing at
## `offset` in its piece's frame. It lights the street.
static func light(kind: String, offset: Vector2) -> Dictionary:
	var spec: Dictionary = CheckpointLampConfig.lights[kind]
	var colour: Color = (
		CheckpointPaintConfig.tube if spec["colour"] == "tube" else CheckpointPaintConfig.sodium
	)
	return {
		"offset": offset, "turn": 0.0, "colour": colour, "energy": spec["energy"],
		"radius": spec["radius"], "shape": &"round", "rhythm": spec["rhythm"],
		"room_light": false, "street": true, "height": &"overhead", "lift": spec["lift"],
		"rides": false,
	}


## How far (px) from the middle of the lanes the wall face on the `side` of `record` is.
static func _wall(record: Dictionary, side: float) -> float:
	return absf(record["right"] if side > 0.0 else record["left"])


## The more to stand out from the wall on the `side` of `record`: `south_clear` when that wall lies
## south of what stands by it, else nothing.
static func _out_from(record: Dictionary, side: float) -> float:
	var frame: Transform2D = record["frame"]
	var south := frame.basis_xform(Vector2(side, 0.0)).y > 0.5
	return CheckpointSignConfig.south_clear if south else 0.0


## The size a world-upright `size` (width east, depth south) takes along the record's own x and y.
static func own_extent(record: Dictionary, size: Vector2) -> Vector2:
	var frame: Transform2D = record["frame"]
	return (frame.affine_inverse().basis_xform(size)).abs()


## Where the sign's middle stands (own frame): the booth's side, as near the wall as the board may
## while both posts stay clear of the walkers' way and off the lanes.
static func _sign_spot(record: Dictionary, side: float) -> Vector2:
	var cfg := CheckpointSignConfig
	var y: float = record["arm_y"] + cfg.behind_arm
	var frame: Transform2D = record["frame"]
	var across := frame.affine_inverse().basis_xform(Vector2(cfg.posts.x, 0.0))
	var framed := cfg.board + Vector2.ONE * cfg.lip * 2.0
	var reach := own_extent(record, framed).x * 0.5 + 1.0 + _out_from(record, side)
	var least: float = record["half"] + cfg.posts.y * 2.0
	var x := _wall(record, side) - reach
	var way := _way(record)
	while x > least:
		var at := Vector2(side * x, y)
		if [at - across, at + across].all(
			func(post: Vector2) -> bool:
				return absf(post.x) >= least and _clear(way, post, cfg.walk_clear)
		):
			return at
		x -= 2.0
	return Vector2(side * (_wall(record, side) - reach), y)


## The walkers' way to the gate (own frame): `link.path`, none for a record without one.
static func _way(record: Dictionary) -> PackedVector2Array:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var out := PackedVector2Array()
	for point: Vector2 in record.get("link", {}).get("path", PackedVector2Array()):
		out.append(back * point)
	return out


## Whether `point` lies at least `room` px from every stretch of `way`.
static func _clear(way: PackedVector2Array, point: Vector2, room: float) -> bool:
	for i in way.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(point, way[i], way[i + 1])
		if point.distance_to(near) < room:
			return false
	return true
