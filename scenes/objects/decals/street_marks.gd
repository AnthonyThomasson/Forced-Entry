extends "res://scenes/objects/decals/decal_layer.gd"
## The marks laid over one piece of street (Objects domain): a Floor drawn by the street painter
## whose definition carries `marks` (`{ seed, lane, edges }`) gets this child. The
## street's tiles carry only grain and slab joints, so everything with a shape lies here, each its
## own size, turn and detail, seeded: on a sidewalk the odd slab of another shade or with a broken
## corner (clustered on the slab grid), cracks, stains, gum and weeds, and its curb along `edges`
## (the sides facing the road); on a road the worn lane dashes down its middle (`lane`), cracks,
## patches and oil, and litter and puddles gathered in the gutter along `edges` (the sides by the
## sidewalk), the odd puddle out on the road. A road's marks may also carry `crossings`
## (`[{ side, reach }]`: a worn zebra crossing with its stop line at the road's end `side`, `reach`
## px deep, the end a junction lies at; a kerb extension's strip beside a road carries them too) and
## `glyphs` (`[{ side, from, length, text }]`: a lane number and an arrow on the approach to the
## junction at `side`, `from` px in from that end and `length` long, in the lane heading for it).
## `along_x` says whether the piece's road runs along x; a piece without it runs along its longer
## side. A parking lot's asphalt, or a parked side's, may carry `bays`
## (`{ lines, slants, width, worn, seed, origin }`: the rects of the lines painted between its bays
## and the `slants`, `[from, to]` centre lines of the slanted ones (none: no slanted lines), `width`
## wide (none: `ObjectArtBayConfig.slant_width`), in the frame of the lot (a parked side's: of the
## district's layout), this floor `origin` px into it (none: its own frame); worn paint is faded,
## each line broken and shortened, and the lot stained with 1-3 oil drips, all seeded by the lot's
## `seed` (none: the marks' `seed`), so a lot's floors wear as one). A parked side's asphalt may
## also carry `zones` (`{ lines, words, origin }`: the loading zones on it: the rects of their
## yellow lines and their `words` `[{ at, text, facing }]`, each painted along its lane with its
## middle at `at`, reading along `facing`, its letters' tops toward the left of that way; both in
## the district layout's frame, this floor `origin` px into it; a floor holding a word lays it
## whole, even past its own end). Data only (the 3D render lays the marks, `wear_mesh.gd`; the
## kerb, the bay lines and the zones' lines are the street mesh's own), registers nothing; `laid`
## says where the crossings, glyphs, bay lines, slanted bay lines, bay stains, zone lines and words
## went. Tuning: ObjectArtStreetConfig, ObjectArtCrossingConfig, ObjectArtRoadGlyphConfig,
## ObjectArtBayConfig.

const ObjectArt = preload("res://scenes/objects/art/object_art.gd")
const RoadText = preload("res://scenes/objects/art/road_text_painter.gd")
## Litter gathers within this many px of the curb.
const GUTTER := 14.0

## The street piece's size (px).
var _size: Vector2
## A sidewalk (else a road).
var _sidewalk := false
## Whether the piece's length runs along x (the marks' `along_x`, else its longer side).
var _along_x := true
## The sides (Vector2.UP …) the curb or gutter runs along.
var _edges: Array = []
## The litter laid so far, so no two pieces overlap.
var _litter: Array[Rect2] = []
## What `laid` answers, by kind (`crossing`, `glyph`, `bay`, `slant`, `slant_paint`, `stain`,
## `zone`, `word`): rects (a `slant`: a `[from, to]` segment) in this layer's frame.
var _laid: Dictionary = {}


## Lay the marks of a street piece `size` px (the floor's `art_opts.kind` and `marks`; its tile grid
## starts `tile_offset` px into the tile at the floor's corner) as a child of `floor_node`; returns
## this node.
func setup_marks(
	floor_node: Node,
	size: Vector2,
	art_opts: Dictionary,
	marks: Dictionary,
	tile_offset: Vector2,
) -> Node:
	setup("StreetMarks")
	_size = size
	_sidewalk = String(art_opts.get("kind", "asphalt")) == "sidewalk"
	_edges = marks.get("edges", [])
	_along_x = marks.get("along_x", size.x >= size.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(marks.get("seed", 0))
	if _sidewalk:
		_slabs(rng, tile_offset)
		_walk_wear(rng)
		_crossings(rng, marks.get("crossings", []))
	else:
		if marks.get("lane", false):
			_lane(rng)
		_crossings(rng, marks.get("crossings", []))
		_glyphs(rng, marks.get("glyphs", []))
		_road_wear(rng)
		_strew(rng)
		_bays(int(marks.get("seed", 0)), marks.get("bays", {}))
		_zones(int(marks.get("seed", 0)), marks.get("zones", {}))
	floor_node.add_child(self)
	return self


## How wide a lane glyph is on a road `across` px wide: one lane less its margin
## (`SharedTextures` warms the glyph at this width).
static func lane_width(across: float) -> float:
	return across * 0.5 - ObjectArtStreetConfig.glyph_lane_margin


## The footprint (px, as it lies) of the word `text` painted reading along `facing`
## (`SharedTextures` warms it so).
static func word_foot(text: String, facing: Vector2) -> Vector2:
	var size := RoadText.size_of(text)
	return size if facing.x != 0.0 else Vector2(size.y, size.x)


## The side the art of a word reading along `facing` faces (`ObjectArt.flat_facing`'s): where its
## letters' feet point, to the right of the way it reads.
static func word_front(facing: Vector2) -> Vector2:
	return Vector2(-facing.y, facing.x)


## The rects of the `kind` (`crossing`, `glyph`, `word`, `zone`: the lines of loading zones; or
## `bay`: the painted bay lines, the pieces left of them when worn; `slant`: the
## `PackedVector2Array([from, to])` centre lines of the slanted bay lines, clipped to this piece,
## the pieces left of them when worn; `slant_paint`: the same clipped to this piece grown by half
## the line's width, what the paint of the piece needs) marks laid on this piece, in its frame.
func laid(kind: String) -> Array:
	return _laid.get(kind, [])


## The band `width` px wide, `inset` px in from this piece's `side` edge, along its whole length.
func _edge_band(side: Vector2, inset: float, width: float) -> Rect2:
	match side:
		Vector2.UP:
			return Rect2(0, inset, _size.x, width)
		Vector2.DOWN:
			return Rect2(0, _size.y - inset - width, _size.x, width)
		Vector2.LEFT:
			return Rect2(inset, 0, width, _size.y)
	return Rect2(_size.x - inset - width, 0, width, _size.y)


## The piece's length, the way it runs.
func _length() -> float:
	return _size.x if _along_x else _size.y


## A random point near the middle line of the piece, along its length.
func _along(rng: RandomNumberGenerator, spread: float) -> Vector2:
	var t := rng.randf() * _length()
	var mid := Vector2(t, _size.y * 0.5) if _along_x else Vector2(_size.x * 0.5, t)
	return mid + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))


## Render a mark of `kind` tinted from `tone` into `r`, its art lying along the rect's long side.
func _mark(rng: RandomNumberGenerator, kind: String, r: Rect2, tone: Color, extra := {}) -> void:
	var facing: Vector2 = ([Vector2.LEFT, Vector2.RIGHT][rng.randi_range(0, 1)]
			if r.size.y > r.size.x
			else [Vector2.DOWN, Vector2.UP][rng.randi_range(0, 1)])
	var opts := { "kind": kind, "v": rng.randi_range(0, ObjectArtWearConfig.variants - 1) }
	opts.merge(extra)
	add(ObjectArt.flat_facing("wear", r.size, tone, facing, opts), r, StringName(kind))


## A mark's rect round `at`: `size` (rounded to even px), turned a quarter at random.
static func _mark_rect(rng: RandomNumberGenerator, at: Vector2, size: Vector2) -> Rect2:
	size = (size / 2.0).round() * 2.0
	if rng.randf() < 0.5:
		size = Vector2(size.y, size.x)
	return Rect2((at - size * 0.5).round(), size)


# --- Sidewalk -------------------------------------------------------------------------------------


## The odd slab of another shade (a newer one, a dirtier one) or with a broken corner, in clusters
## of one to three neighbouring slabs on the slab grid.
func _slabs(rng: RandomNumberGenerator, tile_offset: Vector2) -> void:
	var slab := ObjectArtStreetConfig.slab_px
	# Where the slab grid starts.
	var origin := -Vector2(fposmod(tile_offset.x, slab), fposmod(tile_offset.y, slab))
	var cells := Vector2i(ceili((_size.x - origin.x) / slab), ceili((_size.y - origin.y) / slab))
	var taken := {}
	var bounds := Rect2(Vector2.ZERO, _size)
	for _c in int(_length() / ObjectArtStreetConfig.slab_cluster_run) + 1:
		var cell := Vector2i(rng.randi_range(0, cells.x - 1), rng.randi_range(0, cells.y - 1))
		for _m in rng.randi_range(1, 3):
			var at: Vector2i = cell + ([
				Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP,
			][rng.randi_range(0, 4)] as Vector2i)
			var r := Rect2(
				origin + Vector2(at) * slab + Vector2.ONE,
				Vector2(slab - 1.0, slab - 1.0),
			)
			if taken.has(at) or not bounds.encloses(r):
				continue
			taken[at] = true
			_odd_slab(rng, r)
			cell = at


## The slab in `r` made odd: mostly another shade of the pavement, else a broken corner.
func _odd_slab(rng: RandomNumberGenerator, r: Rect2) -> void:
	var pavement := ObjectArtStreetConfig.sidewalk_color
	if rng.randf() < 0.7:
		var shade := [-2, -1, 1, 2][rng.randi_range(0, 3)] as int
		var tone := (pavement.lightened(0.05 * shade)
				if shade > 0
				else pavement.darkened(-0.05 * shade))
		_mark(rng, "slab", r, tone)
	else:
		var chip := float(rng.randi_range(6, 12))
		var corner := Vector2(
			0.0 if rng.randf() < 0.5 else r.size.x - chip,
			0.0 if rng.randf() < 0.5 else r.size.y - chip,
		)
		_mark(rng, "chip", Rect2(r.position + corner, Vector2(chip, chip)), pavement)


## Clusters of 1-2 cracks, stains, gum and weeds along the sidewalk.
func _walk_wear(rng: RandomNumberGenerator) -> void:
	var bounds := Rect2(Vector2.ZERO, _size)
	for _c in int(_length() / ObjectArtStreetConfig.walk_cluster_run):
		var p := _along(rng, 4.0)
		for _m in rng.randi_range(1, 2):
			var kind: String = WeightedPick.pick(rng, ObjectArtStreetConfig.walk_wear)
			var size := (Vector2(rng.randf_range(24, 40), rng.randf_range(8, 14))
					if kind in ["crack", "weeds"]
					else Vector2(rng.randf_range(10, 22), rng.randf_range(8, 18)))
			var r := _mark_rect(
				rng,
				p + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)),
				size,
			)
			if bounds.encloses(r):
				_mark(rng, kind, r, ObjectArtStreetConfig.sidewalk_color)


# --- Road -----------------------------------------------------------------------------------------


## The lane line down the road's middle: every dash its own length, gap and wear, the odd one gone.
func _lane(rng: RandomNumberGenerator) -> void:
	var mid := (_size.y if _along_x else _size.x) * 0.5
	var t := rng.randf_range(4.0, 30.0)
	while t < _length() - 34.0:
		var length := float(rng.randi_range(22, 30))
		var roll := rng.randf()
		if roll >= 0.06:  # Else: worn away altogether.
			var fade := rng.randi_range(2, 5) if roll < 0.2 else rng.randi_range(6, 10)
			var across := mid - 2.0 + float(rng.randi_range(-1, 0))
			var width := float(rng.randi_range(3, 4))
			var r := (Rect2(Vector2(t, across), Vector2(length, width))
					if _along_x
					else Rect2(Vector2(across, t), Vector2(width, length)))
			_mark(rng, "dash", r.abs(), ObjectArtStreetConfig.lane_color, { "fade": fade })
		t += length + rng.randf_range(24.0, 32.0)


## The worn zebra crossing and stop line at each of `entries`' ends of the road.
func _crossings(rng: RandomNumberGenerator, entries: Array) -> void:
	for entry: Dictionary in entries:
		var side: Vector2 = entry["side"]
		var reach: float = entry["reach"]
		var across := _across(side)
		var rect := _along_rect(side, 0.0, reach, 0.0, across)
		var texture := ObjectArt.flat_facing(
			"crossing",
			Vector2(across, reach),
			Color.WHITE,
			side,
			{ "v": rng.randi_range(0, 7) },
		)
		_lay("crossing", texture, rect)


## The lane number and arrow at each of `entries`' ends, in the lane heading for the junction there
## (the right-hand lane: to the right of the way to it, `side` turned a quarter clockwise).
func _glyphs(rng: RandomNumberGenerator, entries: Array) -> void:
	for entry: Dictionary in entries:
		var side: Vector2 = entry["side"]
		var across := _across(side)
		var lane_w := lane_width(across)
		var axis := Vector2.RIGHT if side.x == 0.0 else Vector2.DOWN
		var centre := across * 0.5 + side.rotated(PI * 0.5).dot(axis) * across * 0.25
		var rect := _along_rect(
			side, float(entry["from"]), float(entry["length"]), centre - lane_w * 0.5, lane_w,
		)
		var texture := ObjectArt.flat_facing(
			"road_glyph",
			Vector2(lane_w, float(entry["length"])),
			Color.WHITE,
			side,
			{ "text": entry["text"], "v": rng.randi_range(0, 7) },
		)
		_lay("glyph", texture, rect)


## The loading zones on a parked side's asphalt (`zones`, see the header): their yellow lines, cut
## to this floor, which the street mesh paints (recorded as `zone`, as the bay lines are), and their
## words, decals (`word`), each worn from its own stream of the marks' seed.
func _zones(marks_seed: int, zones: Dictionary) -> void:
	var corner: Vector2 = zones.get("origin", Vector2.ZERO)
	for line: Rect2 in zones.get("lines", []):
		var cut := line.intersection(Rect2(corner, _size))
		if cut.size.x > 0.0 and cut.size.y > 0.0:
			_record("zone", Rect2(cut.position - corner, cut.size))
	var rng := RandomNumberGenerator.new()
	var words: Array = zones.get("words", [])
	for i in words.size():
		rng.seed = hash([marks_seed, "word", i])
		_word(rng, words[i], corner)


## The word `entry` (`{ at, text, facing }`, see the header) of a floor `corner` px into the
## layout.
func _word(rng: RandomNumberGenerator, entry: Dictionary, corner: Vector2) -> void:
	var facing: Vector2 = entry["facing"]
	var foot := word_foot(entry["text"], facing)
	var texture := ObjectArt.flat_facing(
		"road_text",
		foot,
		Color.WHITE,
		word_front(facing),
		{ "text": entry["text"], "v": rng.randi_range(0, 7) },
	)
	_lay("word", texture, Rect2((entry["at"] as Vector2) - corner - foot * 0.5, foot))


## A parking lot's bay lines (`bays`, see the header): the street mesh paints what is recorded here,
## so they are no decals. A slanted line is recorded twice: as `slant`, the part of its centre line
## on the floor, and as `slant_paint`, the part within half its width of the floor, which the mesh
## cuts to the floor, so the strips of the floors a line crosses meet exactly, whatever the cut,
## even for a line just off a floor (`width`: the paint's, `ObjectArtBayConfig.slant_width` when the
## lot gives none). `lines` and `slants` lie in the lot's frame and this floor lies `origin`
## px into it, so each line is laid where it crosses the floor, in its frame. Worn paint is broken
## up line by line, each from its own stream of the lot's `seed` (the marks' seed when it has none),
## so a line the floors of a lot cut stays as it is wherever it is cut, and the lot is stained as a
## whole (`_bay_oil`); all streams are apart from the road's, which lies as it would on fresh paint.
func _bays(marks_seed: int, bays: Dictionary) -> void:
	var lines: Array = bays.get("lines", [])
	var slants: Array = bays.get("slants", [])
	var lot_seed := int(bays.get("seed", marks_seed))
	var floor_rect := Rect2(bays.get("origin", Vector2.ZERO), _size)
	# Where the centre of a slanted line has paint on this floor: within half its width of it.
	var reach := floor_rect.grow(float(bays.get("width", ObjectArtBayConfig.slant_width)) * 0.5)
	var worn: bool = bays.get("worn", false)
	var rng := RandomNumberGenerator.new()
	for i in lines.size():
		var pieces: Array[Rect2] = [lines[i]]
		if worn:
			rng.seed = hash([lot_seed, "bay", i])
			pieces = _worn_line(rng, lines[i])
		for piece in pieces:
			var cut := piece.intersection(floor_rect)
			if cut.size.x > 0.0 and cut.size.y > 0.0:
				_record("bay", Rect2(cut.position - floor_rect.position, cut.size))
	for i in slants.size():
		var pieces: Array = [slants[i]]
		if worn:
			rng.seed = hash([lot_seed, "slant", i])
			pieces = _worn_slant(rng, slants[i])
		for piece: PackedVector2Array in pieces:
			_lay_slant("slant", _clip_segment(piece, floor_rect), floor_rect.position)
			_lay_slant("slant_paint", _clip_segment(piece, reach), floor_rect.position)
	if worn:
		_bay_oil(lot_seed, lines, slants, floor_rect)


## Remember the segment `cut` (in the lot's frame, none: not on the floor) under `kind`, in the
## frame of the floor that lies `corner` px into the lot.
func _lay_slant(kind: String, cut: PackedVector2Array, corner: Vector2) -> void:
	if cut.size() == 2:
		_record(kind, PackedVector2Array([cut[0] - corner, cut[1] - corner]))


## What is left of a worn `line`: pieces along its long side with gaps between, its start frayed
## and the odd piece after the first gone.
func _worn_line(rng: RandomNumberGenerator, line: Rect2) -> Array[Rect2]:
	var along := Vector2.RIGHT if line.size.x >= line.size.y else Vector2.DOWN
	var width := minf(line.size.x, line.size.y)
	var out: Array[Rect2] = []
	for run: Vector2 in _worn_runs(rng, maxf(line.size.x, line.size.y)):
		var size := along * (run.y - run.x) + along.orthogonal().abs() * width
		out.append(Rect2(line.position + along * run.x, size))
	return out


## What is left of a worn slanted `line` (`[from, to]`): the pieces `_worn_runs` leaves along it.
func _worn_slant(rng: RandomNumberGenerator, line: PackedVector2Array) -> Array:
	var along := (line[1] - line[0]).normalized()
	var out: Array = []
	for run: Vector2 in _worn_runs(rng, line[0].distance_to(line[1])):
		out.append(PackedVector2Array([line[0] + along * run.x, line[0] + along * run.y]))
	return out


## The stretches (`x` to `y`, px from the start) of a worn line `length` px long that keep their
## paint: pieces with gaps between, the start frayed and the odd piece after the first gone.
func _worn_runs(rng: RandomNumberGenerator, length: float) -> Array[Vector2]:
	var pieces := ObjectArtBayConfig.worn_piece
	var gaps := ObjectArtBayConfig.worn_gap
	var at := minf(rng.randf_range(0.0, gaps.y), length * 0.2)
	var first := true
	var out: Array[Vector2] = []
	while at < length:
		var run := minf(rng.randf_range(pieces.x, pieces.y), length - at)
		if rng.randf() >= ObjectArtBayConfig.worn_missing or first:
			out.append(Vector2(at, at + run))
		first = false
		at += run + rng.randf_range(gaps.x, gaps.y)
	return out


## The part of the segment `line` (`[from, to]`) inside `rect`, as a segment of the same way round,
## or an empty array when none of it (more than a point) is.
static func _clip_segment(line: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var from := line[0]
	var heading := line[1] - from
	var near := 0.0
	var far := 1.0
	var bounds := [
		[-heading.x, from.x - rect.position.x], [heading.x, rect.end.x - from.x],
		[-heading.y, from.y - rect.position.y], [heading.y, rect.end.y - from.y],
	]
	for bound: Array in bounds:
		var slope: float = bound[0]
		var room: float = bound[1]
		if is_zero_approx(slope):
			if room < 0.0:
				return PackedVector2Array()
			continue
		var at := room / slope
		if slope < 0.0:
			near = maxf(near, at)
		else:
			far = minf(far, at)
	if (far - near) * heading.length() < 0.01:
		return PackedVector2Array()
	return PackedVector2Array([
		line[0] if near <= 0.0 else from + heading * near,
		line[1] if far >= 1.0 else from + heading * far,
	])


## The oil stains of the lot of `lines` and `slants`: 1-3 drawn by the lot (each from its own
## stream of `lot_seed`), within the stretch its lines span. This floor lays those that lie on it
## (by the stain's middle), kept inside it, as oil decals and as `stain`.
func _bay_oil(lot_seed: int, lines: Array, slants: Array, floor_rect: Rect2) -> void:
	var span := Rect2()
	var started := false
	for line: Rect2 in lines:
		span = line if not started else span.merge(line)
		started = true
	for slant: PackedVector2Array in slants:
		for point in slant:
			span = Rect2(point, Vector2.ZERO) if not started else span.expand(point)
			started = true
	if not started:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([lot_seed, "oil"])
	for i in rng.randi_range(ObjectArtBayConfig.worn_oil.x, ObjectArtBayConfig.worn_oil.y):
		rng.seed = hash([lot_seed, "stain", i])
		var at := Vector2(
			rng.randf_range(span.position.x, span.end.x),
			rng.randf_range(span.position.y, span.end.y),
		)
		var r := _mark_rect(rng, at, _road_mark_size(rng, "oil"))
		if not floor_rect.has_point(r.get_center()):
			continue
		r.position = (r.position - floor_rect.position).clamp(
			Vector2.ZERO, (_size - r.size).max(Vector2.ZERO)
		)
		if Rect2(Vector2.ZERO, _size).encloses(r):
			_mark(rng, "oil", r, ObjectArtStreetConfig.asphalt_color)
			_record("stain", r)


## How wide the road is across the way to its end at `side`.
func _across(side: Vector2) -> float:
	return _size.x if side.x == 0.0 else _size.y


## The rect `length` px long, `from` px in from this piece's end at `side`, `across_len` wide
## starting `across_at` from the piece's edge.
func _along_rect(
	side: Vector2,
	from: float,
	length: float,
	across_at: float,
	across_len: float,
) -> Rect2:
	match side:
		Vector2.DOWN:
			return Rect2(across_at, _size.y - from - length, across_len, length)
		Vector2.UP:
			return Rect2(across_at, from, across_len, length)
		Vector2.RIGHT:
			return Rect2(_size.x - from - length, across_at, length, across_len)
	return Rect2(from, across_at, length, across_len)


## Draw `texture` over `rect` and remember it under `kind`.
func _lay(kind: String, texture: Texture2D, rect: Rect2) -> void:
	add(texture, rect, StringName(kind))
	_record(kind, rect)


## Remember `rect` (a `Rect2`, or a slant's `[from, to]`) under `kind` (`laid`).
func _record(kind: String, rect: Variant) -> void:
	if not _laid.has(kind):
		_laid[kind] = []
	_laid[kind].append(rect)


## Clusters of 1-3 cracks, patches and oil out on the road, off its gutter.
func _road_wear(rng: RandomNumberGenerator) -> void:
	var bounds := Rect2(Vector2.ZERO, _size).grow(-4.0)
	for _c in int(_size.x * _size.y / ObjectArtStreetConfig.road_cluster_area):
		var p := Vector2(
			rng.randf_range(30, maxf(30, _size.x - 30)),
			rng.randf_range(30, maxf(30, _size.y - 30)),
		)
		for _m in rng.randi_range(1, 3):
			var at := p + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(0, 50)
			var kind: String = WeightedPick.pick(rng, ObjectArtStreetConfig.road_wear)
			var r := _mark_rect(rng, at, _road_mark_size(rng, kind))
			if bounds.encloses(r) and not _in_gutter(r):
				_mark(rng, kind, r, ObjectArtStreetConfig.asphalt_color)


## The size of a road mark of `kind`: a long crack, a patch, or a smaller stain.
static func _road_mark_size(rng: RandomNumberGenerator, kind: String) -> Vector2:
	match kind:
		"crack":
			return Vector2(rng.randf_range(40, 110), rng.randf_range(10, 20))
		"patch":
			return Vector2(rng.randf_range(24, 60), rng.randf_range(18, 40))
	return Vector2(rng.randf_range(20, 50), rng.randf_range(14, 32))


## Litter and puddles where they gather: clusters of one to three in the gutter, and the odd puddle
## out on the road.
func _strew(rng: RandomNumberGenerator) -> void:
	for side: Vector2 in _edges:
		var run := _size.x if side.x == 0.0 else _size.y
		for _c in int(run / ObjectArtStreetConfig.litter_cluster_run * 0.7):
			var t := rng.randf() * run
			var depth := rng.randf_range(4.0, GUTTER)
			_litter_cluster(rng, _gutter_point(side, t, depth))
	if rng.randf() < 0.5:  # Rain standing in a dip in the road.
		_litter_piece(
			rng,
			Vector2(
				rng.randf_range(40, maxf(40, _size.x - 40)),
				rng.randf_range(40, maxf(40, _size.y - 40)),
			),
			true,
		)


## The point `t` px along this piece's `side` edge, `depth` px in from it.
func _gutter_point(side: Vector2, t: float, depth: float) -> Vector2:
	match side:
		Vector2.UP:
			return Vector2(t, depth)
		Vector2.DOWN:
			return Vector2(t, _size.y - depth)
		Vector2.LEFT:
			return Vector2(depth, t)
	return Vector2(_size.x - depth, t)


## One to three pieces of litter (some puddles) gathered round `p`.
func _litter_cluster(rng: RandomNumberGenerator, p: Vector2) -> void:
	for m in rng.randi_range(1, 3):
		var at := p + (Vector2.ZERO
				if m == 0
				else Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(16, 44))
		_litter_piece(rng, at, rng.randf() < 0.45)


## One puddle or heap of trash centred near `at`, if it lies on the piece clear of the litter
## already down.
func _litter_piece(rng: RandomNumberGenerator, at: Vector2, puddle: bool) -> void:
	var size := (Vector2(rng.randi_range(36, 70), rng.randi_range(22, 40))
			if puddle
			else Vector2(rng.randi_range(18, 30), rng.randi_range(14, 22)))
	size = (size / 2.0).round() * 2.0
	var facing: Vector2 = [
		Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT,
	][rng.randi_range(0, 3)]
	var foot := Vector2(size.y, size.x) if facing.x != 0.0 else size
	var r := Rect2((at - foot * 0.5).round(), foot)
	if (not Rect2(Vector2.ZERO, _size).grow(-2.0).encloses(r)
			or _litter.any(func(q: Rect2) -> bool: return q.grow(6).intersects(r))):
		return
	_litter.append(r)
	var opts := {
		"kind": "puddle" if puddle else "trash",
		"v": rng.randi_range(0, ObjectArtWearConfig.variants - 1),
	}
	add(
		ObjectArt.flat_facing("decor", size, Color.BLACK, facing, opts),
		r,
		StringName(opts["kind"]),
	)


## Whether `r` reaches into the gutter along one of the piece's edges.
func _in_gutter(r: Rect2) -> bool:
	for side: Vector2 in _edges:
		if _edge_band(side, 0.0, GUTTER).intersects(r):
			return true
	return false
