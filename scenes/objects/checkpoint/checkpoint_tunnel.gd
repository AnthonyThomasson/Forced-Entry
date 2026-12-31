class_name CheckpointTunnel
## Objects domain (interface 31): the far end of a checkpoint, its sign and its floodlights, built
## from its record as still pieces (`CheckpointTunnelPiece`) under the `Checkpoint`: the concrete
## tunnel portal and its dark roof past the mouth, the "DISTRICT EXIT" sign and its neon column, and
## a sodium floodlight either side. Every place comes from the record: `frame` maps
## the checkpoint's own frame to the world (-y out of the district, x right looking out, quarter
## turns, never mirrored), `left` / `right` are the opening's wall faces, `mouth_y` the tunnel's
## mouth and `end_y` its closed end.

const Glyphs := preload("res://scenes/objects/art/glyphs.gd")


## The pieces of `record`'s far end, under `checkpoint`.
static func build(record: Dictionary, checkpoint: Checkpoint) -> void:
	_portal(record, checkpoint)
	_roof(record, checkpoint)
	_tube(record, checkpoint)
	_exit_words(record, checkpoint)
	CheckpointTunnelStands.build(record, checkpoint)


## The concrete portal at the mouth: a post at each wall face, a beam across, a hazard stripe and a
## rust ledge on it. Its frame's origin is the mouth's middle, x as the record's, -y out.
static func _portal(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointPortalConfig
	var mouth: float = record["mouth_y"]
	var left: float = record["left"]
	var right: float = record["right"]
	var roof := CheckpointRoofConfig.height
	var top := roof + cfg.post_over
	var posts := _posts(left, right)
	var beam := Rect2(left - cfg.beam_over, cfg.beam_front - cfg.beam_depth,
			right - left + cfg.beam_over * 2.0, cfg.beam_depth)
	var solids: Array = []
	for rect: Rect2 in posts:
		solids.append({ "rect": rect, "base": 0.0, "top": top })
	solids.append({ "rect": beam, "base": roof - cfg.beam_drop,
			"top": roof - cfg.beam_drop + cfg.beam_height, "overhead": true })
	var piece := piece_at(&"portal", Vector2(0.0, mouth), record)
	piece.solids = solids
	piece.shape = {
		"posts": posts, "beam": beam, "left": left, "right": right, "top": top, "roof": roof,
		"base": roof - cfg.beam_drop, "beam_height": cfg.beam_height,
		"stripe": cfg.stripe, "stripe_depth": cfg.stripe_depth, "ledge": cfg.ledge,
		"chips": cfg.chips,
		"shade_radius": cfg.shade_radius, "shade_strength": cfg.shade_strength,
		"shade_width": right - left + CheckpointRoofConfig.over * 2.0,
		"concrete": CheckpointPaintConfig.concrete, "rust": CheckpointPaintConfig.rust,
		"hazard": CheckpointPaintConfig.hazard, "black": CheckpointPaintConfig.black,
	}
	add(piece, checkpoint)


## The footprints of the portal's two posts, at the wall faces `left` and `right`.
static func _posts(left: float, right: float) -> Array:
	var cfg := CheckpointPortalConfig
	var front := cfg.post_front - cfg.post.y
	return [
		Rect2(left + cfg.post_in - cfg.post.x, front, cfg.post.x, cfg.post.y),
		Rect2(right - cfg.post_in, front, cfg.post.x, cfg.post.y),
	]


## The dark roof from the back of the portal's beam (nearer the city its footprint would darken the
## beam, which the sun lights) to `past_end` beyond the closed end, a slab wider than the opening.
## Its frame's origin is the mouth's middle.
static func _roof(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointRoofConfig
	var mouth: float = record["mouth_y"]
	var left: float = record["left"]
	var right: float = record["right"]
	var far: float = record["end_y"] - cfg.past_end - mouth
	var near := CheckpointPortalConfig.beam_front - CheckpointPortalConfig.beam_depth
	var slab := Rect2(left - cfg.over, far, right - left + cfg.over * 2.0, near - far)
	var piece := piece_at(&"roof", Vector2(0.0, mouth), record)
	piece.solids = [{ "rect": slab, "base": cfg.height, "top": cfg.height + cfg.thickness,
			"overhead": true }]
	piece.sky_covers = [slab.grow_individual(cfg.lip_out, 0.0, cfg.lip_out, 0.0)]
	piece.shape = {
		"slab": slab, "height": cfg.height, "thickness": cfg.thickness, "mid": (left + right) * 0.5,
		"rib_step": cfg.rib_step, "rib_depth": cfg.rib_depth, "rib_height": cfg.rib_height,
		"shaft": cfg.shaft, "shaft_gap": cfg.shaft_gap, "lip": cfg.lip, "lip_out": cfg.lip_out,
		"roof": CheckpointPaintConfig.roof, "void": CheckpointPaintConfig.void_dark,
	}
	add(piece, checkpoint)


## The stuttering tube light over the mouth, a lamp of its own just past the portal.
static func _tube(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointLampConfig
	var front := cfg.tube_front + cfg.tube.y * 0.5
	var piece := piece_at(&"tube", Vector2(0.0, record["mouth_y"] + front), record)
	piece.lights = [CheckpointTunnelStands.light("tube",
			Vector2(0.0, cfg.tube_light_front - front))]
	piece.shape = {
		"tube": cfg.tube, "height": CheckpointRoofConfig.height - cfg.tube.z,
		"color": CheckpointPaintConfig.tube,
	}
	add(piece, checkpoint)


## "EXIT 07" painted on the roof behind the portal, upright on every side, one number a place.
static func _exit_words(record: Dictionary, checkpoint: Checkpoint) -> void:
	var cfg := CheckpointRoofConfig
	var text := "EXIT %02d" % (int(record["place"]) + 1)
	var size := Vector2(Glyphs.text_width(text, 1), Glyphs.text_height(1)) * cfg.word_px
	var deep: float = CheckpointTunnelStands.own_extent(record, size).y
	var on_beam := deep < CheckpointPortalConfig.beam_depth
	var behind: float = cfg.word_at.x if on_beam else cfg.word_at.y + deep * 0.5
	var y: float = record["mouth_y"] - behind
	var piece := upright_at(&"words", Vector2(record["half"] - cfg.word_at.z, y), record)
	piece.shape = {
		"text": text, "px": cfg.word_px, "height": cfg.height + cfg.word_up,
		"color": CheckpointPaintConfig.white,
	}
	add(piece, checkpoint)


## A piece of `kind` whose origin is at `own` (the record's own frame), turned as the frame is.
static func piece_at(kind: StringName, own: Vector2, record: Dictionary) -> CheckpointTunnelPiece:
	var frame: Transform2D = record["frame"]
	return _made(kind, Transform2D(frame.get_rotation(), frame * own))


## A piece of `kind` whose origin is at `own`, not turned with the frame: its local -y is the
## world's north on every side of the district, so what it says reads upright.
static func upright_at(kind: StringName, own: Vector2, record: Dictionary) -> CheckpointTunnelPiece:
	var frame: Transform2D = record["frame"]
	return _made(kind, Transform2D(0.0, frame * own))


## Stand `piece` under `checkpoint`, where its world transform says.
static func add(piece: CheckpointTunnelPiece, checkpoint: Checkpoint) -> void:
	var placed := piece.transform
	checkpoint.add_child(piece, true)
	piece.global_transform = placed


## A piece named for its `kind` at world transform `at`.
static func _made(kind: StringName, at: Transform2D) -> CheckpointTunnelPiece:
	var piece := CheckpointTunnelPiece.new()
	piece.part = kind
	piece.name = String(kind).to_pascal_case()
	piece.transform = at
	return piece
