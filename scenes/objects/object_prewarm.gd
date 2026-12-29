class_name ObjectPrewarm
extends RefCounted
## Objects domain: the pixel-art requests of its art a district can warm before it is built, each
## `PixelArt.warm`'s flat one (`"flat": true`): the exact arguments the 3D render's textures are
## painted from. A caller says which catalogue rows, sizes, palette tones, wall thicknesses and
## road widths it needs; how a piece's art is asked for (its options, trims, detail variants,
## finish and what it carries) is Objects' own.

const ObjectArt = preload("res://scenes/objects/art/object_art.gd")
const StreetMarks = preload("res://scenes/objects/decals/street_marks.gd")
## The ways a road's marks face.
const _SIDES: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
## The colours a street sign's neon and a neon tube's tone come in.
const _NEONS: Array[String] = ["cyan", "magenta"]
## How many detail variants (`art_opts.v`) a clutter piece comes in: 0 to one under this.
const DETAIL_VARIANTS := 6


## The art of the catalogue `rows`' pieces: each with an art, at its size either way round (a
## rotated or side-facing piece is painted canonical at the swapped size), in its own colour and in
## every tone `palettes` (`{ material: [Color] }`) gives its material, and in each trim it can take.
static func pieces(rows: Array, palettes: Dictionary) -> Array:
	var out: Array = []
	for definition: Dictionary in rows:
		var art: String = definition.get("art", "")
		if art == "":
			continue
		var size: Vector2 = definition["size"]
		var colors: Array = [definition["color"]]
		var material: String = definition.get("material", "")
		for tone: Color in palettes.get(material, []):
			if not colors.has(tone):
				colors.append(tone)
		var overhang: Dictionary = definition.get("overhang", {})
		var part: Vector2 = overhang.get("size", Vector2.ZERO)
		var base: Dictionary = definition.get("art_opts", {})
		for variant: Dictionary in _trims(art, base):
			var opts := base.merged(variant).merged({ "material": material })
			out.append_array(FurnitureArt.requests(
				art, [size, Vector2(size.y, size.x)], colors, opts, part
			))
	return out


## The art of one catalogue row cut to each of the canonical `sizes` (a podium's or a fence's
## segments), in its own colour.
static func segments(definition: Dictionary, sizes: Array) -> Array:
	var opts: Dictionary = definition.get("art_opts", {}).merged(
		{ "material": definition.get("material", "") }
	)
	return FurnitureArt.requests(definition["art"], sizes, [definition["color"]], opts)


## The art of a catalogue row strewn as clutter: at each of the `sizes` it can be scaled to, in
## every detail variant `v`; none for a row with no art.
static func clutter(definition: Dictionary, sizes: Array) -> Array:
	var out: Array = []
	var art: String = definition.get("art", "")
	if art == "":
		return out
	for variant in DETAIL_VARIANTS:
		var opts: Dictionary = definition.get("art_opts", {}).merged({ "v": variant }, true)
		opts = opts.merged({ "material": definition.get("material", "") })
		out.append_array(FurnitureArt.requests(art, sizes, [definition["color"]], opts))
	return out


## The art of the items the emptied pieces of the catalogue `rows` carry (`PieceCarries`: a loose
## crate of a stack is 38 px across, a run of books is as wide as its books, a pallet's wrapped
## boxes): each row of a piece's `carries` and of each loose shelf at both orientations, at its own
## size and colour (a row with a `palette`: every colour of it, the one its piece's place picks).
## `item_of` (`func(key: String) -> Dictionary`) is the catalogue row of an item.
static func carried(rows: Array, item_of: Callable) -> Array:
	var out: Array = []
	for definition: Dictionary in rows:
		if not PieceCarries.carries(definition):
			continue
		var size: Vector2 = definition["size"]
		var places: Array = []
		for turned in [size, Vector2(size.y, size.x)]:
			var spec := PieceHeights.spec_of(definition)
			spec.size = turned
			places.append_array(PieceCarries.canonical(definition, spec))
		for place: Dictionary in places:
			var item := PieceCarries.patched(
				item_of.call(place["key"]), PieceCarries.patch_of(place)
			)
			var opts: Dictionary = item.get("art_opts", {}).merged(
				{ "material": item.get("material", "") }
			)
			var colours: Array = [item["color"]]
			if place.has("palette"):
				colours = ObjectArtDecorConfig.prop_colors[place["palette"]]
			out.append_array(FurnitureArt.requests(
				item["art"],
				[item["size"], Vector2(item["size"].y, item["size"].x)],
				colours,
				opts,
			))
	return out


## The flat tiles of the structure's 3D meshes (`StructureSkin`): the cap of the `wall` definition
## at each of the `thicknesses`, then the tile of each of the `floors` definitions, painted as the
## meshes ask for them. A door's leaf depends on its look and is painted when it is built.
static func structure(floors: Array, wall: Dictionary, thicknesses: Array) -> Array:
	var out: Array = []
	for thickness: float in thicknesses:
		_add(out, ObjectArt.flat_request(
			"wall",
			Vector2(ObjectArtWallConfig.tile_px, thickness),
			wall["color"],
			wall["art_opts"],
		))
	for definition: Dictionary in floors:
		_add(out, _tile_request(definition))
	return out


## The street's decals for roads of each of `road_widths` px across (distinct), as
## `street_marks.gd` sizes them: a crossing the road's width by `crossing_reach`, a lane glyph one
## lane wide by `glyph_length`. `crossing_widths` are further widths only a crossing lies across (a
## parking lane's: no lane glyph lies on it), `words` the words painted along a lane (a loading
## zone's), each reading every way. The glyphs are many and a district lays a few of them: they go
## last, so the sure ones are warm first.
static func street(
	road_widths: Array,
	crossing_reach: float,
	glyph_length: float,
	crossing_widths: Array = [],
	words: Array = [],
) -> Array:
	var out := _word_requests(words)
	var glyphs: Array = []
	for width: float in crossing_widths:
		for side: Vector2 in _SIDES:
			for v in 8:
				out.append(_decal("crossing", Vector2(width, crossing_reach), side, { "v": v }))
	for width: float in road_widths:
		var crossing := Vector2(width, crossing_reach)
		var glyph := Vector2(StreetMarks.lane_width(width), glyph_length)
		for side: Vector2 in _SIDES:
			for v in 8:
				out.append(_decal("crossing", crossing, side, { "v": v }))
				glyphs.append_array(_glyph_requests(glyph, side, v))
	out.append_array(glyphs)
	return out


## The option sets a piece of `art` with `base` options can come in once it is dressed: none, each
## neon trim a light-giving kind can take (`ObjectArt.neon_variants`), a street sign's neon (the
## lamps' choice) and a neon tube's tone (the dresser's).
static func _trims(art: String, base: Dictionary) -> Array:
	var out: Array = []
	for neon: String in ObjectArt.neon_variants(art, base):
		out.append({} if neon == "" else { "neon": neon })
	if base.get("head") == "sign":
		out.append_array(_NEONS.map(func(name: String) -> Dictionary: return { "neon": name }))
	if base.get("kind") == "neon_tube":
		out.append_array(_NEONS.map(func(name: String) -> Dictionary: return { "tone": name }))
	return out


## `request` onto `out`, unless it is empty (an art id Objects does not know).
static func _add(out: Array, request: Dictionary) -> void:
	if not request.is_empty():
		out.append(request)


## The flat tile request of a floor definition (`art`, `color`, `material`, `art_opts`).
static func _tile_request(definition: Dictionary) -> Dictionary:
	return ObjectArt.tile_flat_request(
		definition.get("art", "floor"),
		definition.get("color", Color(0.6, 0.5, 0.4)),
		definition.get("material", ""),
		definition.get("art_opts", {}),
	)


## Each of `words` painted along a lane, reading every way, in every detail variant.
static func _word_requests(words: Array) -> Array:
	var out: Array = []
	for word: String in words:
		for facing: Vector2 in _SIDES:
			var foot := StreetMarks.word_foot(word, facing)
			for v in 8:
				var opts := { "text": word, "v": v }
				out.append(_decal("road_text", foot, StreetMarks.word_front(facing), opts))
	return out


## A lane glyph `size` px facing `side`, detail variant `v`, with every lane number.
static func _glyph_requests(size: Vector2, side: Vector2, v: int) -> Array:
	var out: Array = []
	for number in range(7, 50):
		out.append(_decal("road_glyph", size, side, { "text": "%02d" % number, "v": v }))
	return out


## A decal's request: a painter id's flat one, with the side it faces.
static func _decal(art: String, size: Vector2, facing: Vector2, opts: Dictionary) -> Dictionary:
	var request := ObjectArt.flat_request(art, size, Color.WHITE, opts)
	request["facing"] = facing
	return request
