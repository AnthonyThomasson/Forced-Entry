extends RefCounted
## The pixel-art requests a district shares, handed to WorldGen for its boot pre-warm: the street's
## decals, a road's worn crossings and lane glyphs and the words painted along its lanes
## (`street_marks.gd`). Each request is
## `PixelArt.warm`'s flat one (`"flat": true`, with the side it faces): the exact set of arguments
## `ObjectArt.flat_facing` paints. The furniture and the structure are `DistrictPrewarm`'s.

const ObjectArt = preload("res://scenes/objects/art/object_art.gd")
const StreetMarks = preload("res://scenes/objects/decals/street_marks.gd")
const SIDES: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]


## Every fixed shared district decal, for roads of each of `road_widths` px across (distinct), as
## `street_marks.gd` sizes them: a crossing the road's width by `crossing_reach`, a lane glyph one
## lane wide by `glyph_length`. `crossing_widths` are further widths only a crossing lies across (a
## parking lane's: no lane glyph lies on it), `words` the words painted along a lane (a loading
## zone's), each reading every way. The glyphs are many and a district lays a few of them: they go
## last, so the sure ones are warm first.
static func requests(
	road_widths: Array,
	crossing_reach: float,
	glyph_length: float,
	crossing_widths: Array = [],
	words: Array = [],
) -> Array:
	var out := _word_requests(words)
	var glyphs: Array = []
	for width: float in crossing_widths:
		for side: Vector2 in SIDES:
			for v in 8:
				out.append(_request("crossing", Vector2(width, crossing_reach), side, { "v": v }))
	for width: float in road_widths:
		var crossing := Vector2(width, crossing_reach)
		var glyph := Vector2(StreetMarks.lane_width(width), glyph_length)
		for side: Vector2 in SIDES:
			for v in 8:
				out.append(_request("crossing", crossing, side, { "v": v }))
				glyphs.append_array(_glyph_requests(glyph, side, v))
	out.append_array(glyphs)
	return out


## Each of `words` painted along a lane, reading every way, in every detail variant.
static func _word_requests(words: Array) -> Array:
	var out: Array = []
	for word: String in words:
		for facing: Vector2 in SIDES:
			var foot := StreetMarks.word_foot(word, facing)
			for v in 8:
				var opts := { "text": word, "v": v }
				out.append(_request("road_text", foot, StreetMarks.word_front(facing), opts))
	return out


## A lane glyph `size` px facing `side`, detail variant `v`, with every lane number.
static func _glyph_requests(size: Vector2, side: Vector2, v: int) -> Array:
	var out: Array = []
	for number in range(7, 50):
		out.append(_request("road_glyph", size, side, { "text": "%02d" % number, "v": v }))
	return out


## One complete flat `PixelArt.warm` request for an Objects painter id.
static func _request(art: String, size: Vector2, facing: Vector2, opts: Dictionary) -> Dictionary:
	var request := ObjectArt.flat_request(art, size, Color.WHITE, opts)
	request["facing"] = facing
	return request
