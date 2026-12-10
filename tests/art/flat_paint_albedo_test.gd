extends GameTest
## `PixelArt.render_flat` is a painter's albedo for the 3D render: no bevel, cast shadow or glare
## (the canvas has no light), canonical (one texture whatever angle the piece takes, no lighting
## step), under the `|flat` key, and warmable by a request. The painters that read the light
## directly (cabinet, plant, sofa) paint on.

const Probe := preload("res://tests/art/flat_probe_painter.gd")
const Cabinet := preload("res://scenes/objects/art/cabinet_painter.gd")
const Plant := preload("res://scenes/objects/art/plant_painter.gd")
const Sofa := preload("res://scenes/objects/art/sofa_painter.gd")
const Table := preload("res://scenes/objects/art/table_painter.gd")
const SIZE := Vector2(32, 24)
const COLOR := Color(0.5, 0.4, 0.3)


func describe() -> Dictionary:
	return {
		"name": "A flat render is a painter's albedo",
		"description": "render_flat paints with no light: no bevel, cast shadow or glare, one "
			+ "texture whatever the angle, the |flat key, warmable.",
		"tags": ["art", "cache", "scripted"],
		"timeout": 20.0,
	}


func run(t: TestContext) -> void:
	_flat_key_form(t)
	_no_light_shading(t)
	_one_texture_for_every_angle(t)
	_key_and_emissive(t)
	_light_reading_painters(t)
	_warm(t)


## The flat key is the inputs' key plus `|flat`, and a quarter turn adds its own suffix.
func _flat_key_form(t: TestContext) -> void:
	var base := PixelArt._key(Table, SIZE, COLOR, { "material": "wood" })
	t.check(PixelArt._flat_key(base) == base + "|flat", "the flat key is the base key plus |flat")
	t.check(
		PixelArt._flat_key(base, 1) == base + "|flat|f1",
		"a quarter turn is filed under its own key",
	)


## The probe's bevels, cast shadow and glare leave no trace on a flat canvas: every pixel of the
## big block is its own colour (no finish: material "").
func _no_light_shading(t: TestContext) -> void:
	var flat := PixelArt.render_flat(Probe, SIZE, COLOR).get_image()
	var odd := 0
	for y in flat.get_height():
		for x in flat.get_width():
			var f := flat.get_pixel(x, y)
			if f.a > 0.0 and not PixelCanvas._same(f, COLOR) and (x != 4 or y != 4):
				odd += 1
	t.check(odd == 0, "the flat paint has no bevel or cast shadow: %d shaded pixels" % odd)
	var glazed := PixelArt.render_flat(Probe, SIZE, COLOR, { "material": "ceramic" }).get_image()
	var glints := 0
	for y in glazed.get_height():
		for x in glazed.get_width():
			if glazed.get_pixel(x, y).v > COLOR.v + 0.3 and (x != 4 or y != 4):
				glints += 1
	t.check(glints == 0, "a glaze's glare is skipped on a flat canvas: %d" % glints)
	t.check(
		PixelCanvas._same(flat.get_pixel(4, 4), Color(1.0, 0.9, 0.2)),
		"a plain drawn pixel stays",
	)


## One texture per piece and look, whatever the light or the angle: the light direction is not an
## input, and the pixels are those of a paint on a zero-light canvas.
func _one_texture_for_every_angle(t: TestContext) -> void:
	var opts := { "material": "wood" }
	var first := PixelArt.render_flat(Table, SIZE, COLOR, opts)
	var first_data := first.get_image().get_data()
	var light := ArtCanvasConfig.light_from
	var steps := 16
	var since := StaticLedger.mark()
	for i in steps:
		StaticLedger.override(ArtCanvasConfig, &"light_from", light.rotated(TAU * i / steps))
		var again := PixelArt.render_flat(Table, SIZE, COLOR, opts)
		t.check(again == first, "step %d of the light gets the same texture" % i)
	StaticLedger.put_back(since)
	PixelArt._cache.erase(PixelArt._flat_key(PixelArt._key(Table, SIZE, COLOR, opts)))
	StaticLedger.override(ArtCanvasConfig, &"light_from", light.rotated(1.0))
	var repainted := PixelArt.render_flat(Table, SIZE, COLOR, opts)
	StaticLedger.put_back(since)
	t.check(
		repainted.get_image().get_data() == first_data,
		"a repaint under another world light has the same pixels",
	)


## The emissive twin is the glowing pixels, null when none.
func _key_and_emissive(t: TestContext) -> void:
	var opts := { "material": "metal" }
	var flat := PixelArt.render_flat(Probe, SIZE, COLOR, opts)
	var key := PixelArt._key(Probe, SIZE, COLOR, opts) + "|flat"
	t.check(PixelArt._cache.get(key) == flat, "the texture is cached under the |flat key")
	var glow := PixelArt.emissive_flat(Probe, SIZE, COLOR, opts)
	t.check(glow != null, "a glowing painter has an emissive twin")
	if glow != null:
		var g := glow.get_image()
		t.check(g.get_pixel(4, 4).a > 0.0, "the twin holds the glowing pixel")
		t.check(g.get_pixel(10, 10).a == 0.0, "and is clear elsewhere")
	t.check(
		PixelArt.emissive_flat(Table, SIZE, COLOR, { "material": "wood" }) == null,
		"a painter that glows nothing has no twin",
	)


## Painters that read `c.light` directly paint a fixed neutral side: the same pixels whatever the
## world light, and not the lit paint's.
func _light_reading_painters(t: TestContext) -> void:
	var light := ArtCanvasConfig.light_from
	for painter: Script in [Cabinet, Plant, Sofa]:
		var name := painter.resource_path.get_file()
		var size := Vector2(40, 28)
		var key := PixelArt._flat_key(PixelArt._key(painter, size, COLOR, {}))
		var image := PixelArt.render_flat(painter, size, COLOR).get_image()
		var drawn := 0
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.0:
					drawn += 1
		t.check(drawn > 0, "%s draws something" % name)
		for turn in [1.0, 2.5, 4.0]:
			PixelArt._cache.erase(key)
			var since := StaticLedger.mark()
			StaticLedger.override(ArtCanvasConfig, &"light_from", light.rotated(turn))
			var again := PixelArt.render_flat(painter, size, COLOR).get_image()
			StaticLedger.put_back(since)
			t.check(
				again.get_data() == image.get_data(),
				"%s flat pixels ignore a world light turned by %s" % [name, turn],
			)


## A flat warm request is filed under the |flat key with the synchronous paint's pixels.
func _warm(t: TestContext) -> void:
	var opts := { "material": "stone" }
	var painters: Array[Script] = [Probe, Table]
	var requests: Array = []
	var references: Array[PackedByteArray] = []
	var keys: Array[String] = []
	for painter in painters:
		var texture := PixelArt.render_flat(painter, SIZE, COLOR, opts)
		references.append(texture.get_image().get_data())
		var key := PixelArt._flat_key(PixelArt._key(painter, SIZE, COLOR, opts))
		keys.append(key)
		PixelArt._cache.erase(key)
		PixelArt._emissive.erase(key)
		requests.append({
			"painter": painter, "size": SIZE, "color": COLOR, "opts": opts, "flat": true,
		})
	PixelArt.warm(requests)
	PixelArt.finish_warming()
	for i in requests.size():
		t.check(PixelArt._cache.has(keys[i]), "flat request %d is cached by the warm" % i)
		var again := PixelArt.render_flat(painters[i], SIZE, COLOR, opts)
		t.check(
			again.get_image().get_data() == references[i],
			"flat request %d has the synchronous paint's pixels" % i,
		)
	t.check(
		PixelArt.emissive_flat(Probe, SIZE, COLOR, opts) != null,
		"a warmed flat request keeps its emissive twin",
	)
