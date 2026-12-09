extends GameTest
## The paint of the loading zones of a built district (#298): a yellow outline on the zone's floor,
## a line across the lane inside each of its ends and one along its road side (none along its curb),
## and the word LOADING laid in yellow along the lane, once, reading along the zone's facing with
## its letters upright to whoever reads it from the curb. Read through the street floors'
## `StreetMarks` (`laid`, `decals`), the street's 3D mesh and the published zones
## (`DistrictReads.get_bays`).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const StreetMesh := preload("res://scenes/objects/art/street_mesh.gd")
const BUILT := [4, 8, 19]
## A painted line's width (px), a zone's length along the curb (px).
const LINE := 4.0
const LENGTH := 320.0
## The word is `WORD_LETTERS` letters of the pixel font, `WORD_CELLS` font pixels long (five a
## letter and one between two) and `ROWS` tall.
const WORD_LETTERS := 7
const WORD_CELLS := 41.0
const ROWS := 7.0
## The road lies this far below the pavement, and its paint floats this far over it.
const KERB := 3.0
const MARK_LIFT := 0.3
## A hue between these is yellow.
const YELLOW := Vector2(0.07, 0.19)

## What the built seeds have shown, for the premises.
var _seen := {}


func describe() -> Dictionary:
	return {
		"name": "Loading zones are painted yellow with LOADING along their lane",
		"description": "Each loading zone of a built district has a yellow line inside each of its "
			+ "ends and along its road side, and the word LOADING in yellow along the lane, "
			+ "reading the way traffic drives.",
		"tags": ["worldgen", "district", "street", "parking", "loading", "paint", "3d"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"worldgen.curbs", true)
	s.switch(&"worldgen.loading", true)


func run(t: TestContext) -> void:
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_district(t, district_seed, district)
		district.queue_free()
		await t.frames(2)
	for want: String in ["on a parking lane", "on a cut-in", "along x", "along y",
			"across two floors"]:
		t.check(_seen.has(want), "premise: no built seed has a zone %s" % want)
	_check_off(t)


## Every zone of the built `district` has its outline and its word, and no yellow lies outside one.
func _check_district(t: TestContext, district_seed: int, district: Node2D) -> void:
	var zones := DistrictReads.get_bays(district).filter(
		func(bay: Dictionary) -> bool: return bay["kind"] == "loading",
	)
	if not t.require(not zones.is_empty(), "seed %d: no loading zone" % district_seed):
		return
	var layout := DistrictLayout.compute(district_seed, "")
	var paint := _painted(district)
	for zone: Dictionary in zones:
		var at := "seed %d, block %d's zone" % [district_seed, zone["block"]]
		var rect: Rect2 = zone["rect"]
		_seen["on a cut-in" if Curbs.is_cut(layout, zone) else "on a parking lane"] = true
		_seen["along x" if zone["facing"].x != 0.0 else "along y"] = true
		_check_outline(t, at, zone, paint["lines"])
		_check_yellow(t, at, zone, paint["floors"])
		var words := (paint["words"] as Array).filter(
			func(word: Dictionary) -> bool: return rect.grow(0.5).intersects(word["rect"]),
		)
		if t.require(words.size() == 1, "%s: %d words" % [at, words.size()]):
			_check_word(t, at, zone, words[0])
			if not (words[0]["floor"] as Rect2).grow(0.01).encloses(words[0]["rect"]):
				_seen["across two floors"] = true
	var rects := zones.map(func(zone: Dictionary) -> Rect2: return zone["rect"])
	var marks: Array = paint["lines"] + (paint["words"] as Array).map(
		func(word: Dictionary) -> Rect2: return word["rect"],
	)
	for mark: Rect2 in marks:
		t.check(
			rects.any(func(rect: Rect2) -> bool: return rect.grow(0.01).encloses(mark)),
			"seed %d: zone paint %s outside every zone" % [district_seed, mark],
		)


## The paint of the zones laid on the street floors of `district`, in the world: `{ lines, words,
## floors }`, the line rects, `{ rect, texture, floor }` per word and the floors that hold any.
func _painted(district: Node2D) -> Dictionary:
	var out := { "lines": [], "words": [], "floors": [] }
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer == null:
			continue
		var corner: Vector2 = (piece["rect"] as Rect2).position
		for line: Rect2 in layer.laid("zone"):
			out["lines"].append(Rect2(line.position + corner, line.size))
		if not layer.laid("zone").is_empty():
			out["floors"].append(piece)
		var words: Array = layer.decals().filter(
			func(mark: Array) -> bool: return mark[2] == &"word",
		)
		_add_words(out["words"], words, piece)
	return out


## The word decals `marks` (`[texture, rect, kind]`) of the floor `piece`, added to `words` in the
## world.
func _add_words(words: Array, marks: Array, piece: Dictionary) -> void:
	for mark: Array in marks:
		var rect: Rect2 = mark[1]
		var corner: Vector2 = (piece["rect"] as Rect2).position
		words.append({
			"texture": mark[0],
			"rect": Rect2(rect.position + corner, rect.size),
			"floor": piece["rect"],
		})


## A point of the zone `zone`: `along` px from its back end the way it faces, `deep` px in from its
## road side toward its curb.
func _point(zone: Dictionary, along: float, deep: float) -> Vector2:
	var facing: Vector2 = zone["facing"]
	var kerb := Curbs.kerb_of(zone)
	var rect: Rect2 = zone["rect"]
	return (
		rect.get_center()
		+ facing * (along - LENGTH * 0.5)
		+ kerb * (deep - Curbs.LANE * 0.5)
	)


## A line `LINE` wide lies across the lane inside each end of `zone`, curb to road side, and one
## along its road side, end to end; none along its curb.
func _check_outline(t: TestContext, at: String, zone: Dictionary, lines: Array) -> void:
	var bare: Array = []
	for step in range(2, int(Curbs.LANE), 10):
		for along: float in [LINE * 0.5, LENGTH - LINE * 0.5]:
			_note_bare(bare, _point(zone, along, step), lines)
	for step in range(2, int(LENGTH), 10):
		_note_bare(bare, _point(zone, step, LINE * 0.5), lines)
	t.check(bare.is_empty(), "%s: no yellow line at %s" % [at, bare.slice(0, 4)])
	var kerbed := _point(zone, LENGTH * 0.5, Curbs.LANE - LINE * 0.5)
	t.check(
		not lines.any(func(line: Rect2) -> bool: return line.has_point(kerbed)),
		"%s: a line along its curb" % at,
	)


## `point` onto `bare` unless one of `lines` covers it.
func _note_bare(bare: Array, point: Vector2, lines: Array) -> void:
	if not lines.any(func(line: Rect2) -> bool: return line.has_point(point)):
		bare.append(point)


## The street's mesh paints the lines of `zone` yellow, on the road, over the floors `floors`.
func _check_yellow(t: TestContext, at: String, zone: Dictionary, floors: Array) -> void:
	for spot: Array in [[LINE * 0.5, 40.0], [LENGTH - LINE * 0.5, 100.0], [30.0, LINE * 0.5]]:
		var point := _point(zone, spot[0], spot[1])
		var under := Curbs.at(floors, point)
		if not t.require(
			under.size() == 1,
			"%s: %d painted floors at %s" % [at, under.size(), point],
		):
			continue
		var node: Node2D = under[0]["node"]
		var colour: Variant = _paint_at(node, point - (under[0]["rect"] as Rect2).position)
		t.check(
			colour != null and _is_yellow(colour),
			"%s: its line at %s is painted %s, not yellow" % [at, point, colour],
		)


## The colour of the paint the 3D mesh of the street floor `node` lays flat on the road at `point`
## (the floor's frame); null where there is none.
func _paint_at(node: Node2D, point: Vector2) -> Variant:
	var mesh := StreetMesh.build(node)
	var paint := mesh.get_node_or_null("Paint") as MeshInstance3D
	var out: Variant = null
	if paint != null:
		var arrays := paint.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(0, vertices.size(), 3):
			var face := [vertices[i], vertices[i + 1], vertices[i + 2]].map(
				func(v: Vector3) -> Vector3: return v / RenderConfig.unit
			)
			if _on_road(face) and Geometry2D.point_is_inside_triangle(
				point,
				Vector2(face[0].x, face[0].z),
				Vector2(face[1].x, face[1].z),
				Vector2(face[2].x, face[2].z),
			):
				out = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray)[i]
	mesh.free()
	return out


## Whether the triangle `face` (px) lies flat as paint on the road.
func _on_road(face: Array) -> bool:
	return face.all(func(v: Vector3) -> bool: return absf(v.y - (MARK_LIFT - KERB)) < 0.001)


func _is_yellow(colour: Color) -> bool:
	return colour.h > YELLOW.x and colour.h < YELLOW.y and colour.s > 0.5 and colour.v > 0.5


## The word of `zone` lies along its lane, in the middle of it and inside its lines, over the road
## wear as a lane glyph is, painted yellow, and it reads along the zone's facing: its first letter,
## an L, stands at the back end with its stem there and its foot toward the curb.
func _check_word(t: TestContext, at: String, zone: Dictionary, word: Dictionary) -> void:
	var rect: Rect2 = word["rect"]
	var along_x: bool = zone["facing"].x != 0.0
	var long := rect.size.x if along_x else rect.size.y
	var tall := rect.size.y if along_x else rect.size.x
	t.check(
		(zone["rect"] as Rect2).grow(-LINE).encloses(rect),
		"%s: its word %s is not inside its lines" % [at, rect],
	)
	t.check(
		rect.get_center().distance_to((zone["rect"] as Rect2).get_center()) < 1.0,
		"%s: its word %s is off its middle" % [at, rect],
	)
	var cell := long / WORD_CELLS
	t.check(cell >= 4.0, "%s: its word is only %.0f px long" % [at, long])
	t.expect_near(tall, cell * ROWS, 1.0, "%s: its word of %d letters, its height" % [
		at, WORD_LETTERS,
	])
	_check_ink(t, at, word)
	var stem := _cover(zone, word, _cells(0, 1, 0, 7))
	var foot := _cover(zone, word, _cells(1, 5, 6, 7))
	var blank := _cover(zone, word, _cells(2, 5, 0, 5))
	t.check(
		stem > 0.8 and foot > 0.8 and blank == 0.0,
		"%s: no L at its back end, upright to the curb (stem %.2f, foot %.2f, over it %.2f)" % [
			at, stem, foot, blank,
		],
	)


## The paint of the decal `word` is yellow, and it lies on the layer of a lane glyph.
func _check_ink(t: TestContext, at: String, word: Dictionary) -> void:
	var image: Image = (word["texture"] as Texture2D).get_image()
	var sum := Color(0, 0, 0, 0)
	var inked := 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += pixel
				inked += 1
	if t.require(inked > 100, "%s: its word has %d painted pixels" % [at, inked]):
		t.check(_is_yellow(sum / inked), "%s: its word is %s, not yellow" % [at, sum / inked])
	t.expect_eq(WearMesh.tier_of(&"word"), WearMesh.tier_of(&"glyph"), "%s: the word's layer" % at)


## The font pixels `[column, row]` of columns `from_col` to `to_col` and rows `from_row` to
## `to_row` (the ends left out).
func _cells(from_col: int, to_col: int, from_row: int, to_row: int) -> Array:
	var out: Array = []
	for col in range(from_col, to_col):
		for row in range(from_row, to_row):
			out.append(Vector2(col, row))
	return out


## The share of the points in the middle of the font pixels `cells` that are painted in `word`, a
## word in the middle of `zone`: column 0 at its back end the way the zone faces, row 0 at its road
## side.
func _cover(zone: Dictionary, word: Dictionary, cells: Array) -> float:
	var size: Vector2 = (word["rect"] as Rect2).size
	var long := size.x if zone["facing"].x != 0.0 else size.y
	var tall := size.x + size.y - long
	var from := Vector2(LENGTH - long, Curbs.LANE - tall) * 0.5
	var painted := 0
	var total := 0
	for at: Vector2 in cells:
		for nudge: Vector2 in [Vector2(0.3, 0.3), Vector2(0.7, 0.3), Vector2(0.5, 0.7)]:
			var into := from + (at + nudge) * long / WORD_CELLS
			total += 1
			if _inked(word, _point(zone, into.x, into.y)):
				painted += 1
	return float(painted) / total


## Whether the decal `word` has paint at `point` (world).
func _inked(word: Dictionary, point: Vector2) -> bool:
	var image: Image = (word["texture"] as Texture2D).get_image()
	var rect: Rect2 = word["rect"]
	var pixel := Vector2i(((point - rect.position) / rect.size * Vector2(image.get_size())).floor())
	return image.get_pixelv(pixel.clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)).a > 0.05


## With loading zones off no street floor is asked to paint one.
func _check_off(t: TestContext) -> void:
	var since := StaticLedger.mark()
	StaticLedger.override(WorldGenCurbConfig, &"loading", false)
	var painted := (DistrictLayout.compute(BUILT[0], "")["streets"] as Array).filter(
		func(floor_: Dictionary) -> bool: return floor_.has("zone_paint"),
	)
	StaticLedger.put_back(since)
	t.check(painted.is_empty(), "loading off, %d floors with zone paint" % painted.size())
