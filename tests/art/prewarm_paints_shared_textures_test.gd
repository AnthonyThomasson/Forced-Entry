extends GameTest
## The district's shared-art requests are painted by the pre-warm with the same keys and pixels as
## the synchronous renderer. References are painted first, their cache entries removed, then the
## worker warm must restore exactly those images before the ordinary render fallback is asked.

const SHARED := "res://scenes/objects/shared_textures.gd"


func describe() -> Dictionary:
	return {
		"name": "Pre-warm paints the district's shared textures",
		"description": "Every shared-texture request is cached by worker warming with exactly the "
			+ "pixels a synchronous paint produces.",
		"tags": ["art", "perf"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	# Registered at their own values so the widths are restored however the test ends.
	s.set_static(
		WorldGenDistrictConfig, &"road_widths_across", WorldGenDistrictConfig.road_widths_across
	)
	s.set_static(
		WorldGenDistrictConfig, &"road_widths_down", WorldGenDistrictConfig.road_widths_down
	)
	s.set_static(WorldGenCurbConfig, &"enabled", WorldGenCurbConfig.enabled)
	s.set_static(WorldGenCurbConfig, &"loading", WorldGenCurbConfig.loading)


func run(t: TestContext) -> void:
	var shared = load(SHARED)
	if not t.require(shared != null, "Objects publishes the district's shared-texture requests"):
		return
	var requests: Array = DistrictPrewarm.requests()
	if not t.require(not requests.is_empty(), "the shared-texture list is not empty"):
		return
	var art: Script = preload("res://scenes/art/pixel_art.gd")
	var has_warm: bool = art.get_script_method_list().any(
		func(method: Dictionary) -> bool: return method.get("name") == &"warm",
	)
	if not t.require(has_warm, "PixelArt accepts shared-texture warm requests"):
		return
	var references: Array[PackedByteArray] = []
	var keys := _reference_keys(requests, references)
	art.call(&"warm", requests)
	art.call(&"finish_warming")
	var cache: Dictionary = PixelArt._cache
	for i in requests.size():
		if not t.require(cache.has(keys[i]), "request %d is cached after the warm" % i):
			continue
		var texture := _render(requests[i])
		t.check(
			texture.get_image().get_data() == references[i],
			"request %d has the synchronous paint's pixels" % i,
		)
	_district_asks_only_warm_keys(t)
	_every_road_width_is_warmed(t)
	_loading_words_are_warmed(t)


## Paint every request synchronously, retain its pixels and remove exactly its cache key.
func _reference_keys(requests: Array, references: Array[PackedByteArray]) -> Array:
	var cache: Dictionary = PixelArt._cache
	var emissive: Dictionary = PixelArt._emissive
	var keys: Array = []
	for request: Dictionary in requests:
		var texture := _render(request)
		references.append(texture.get_image().get_data())
		for key in cache:
			if cache[key] == texture:
				keys.append(key)
				cache.erase(key)
				emissive.erase(key)
				break
	return keys


func _render(request: Dictionary) -> Texture2D:
	var facing: Vector2 = request.get("facing", Vector2.DOWN)
	return PixelArt.render_flat(
		request["painter"], request["size"], request["color"], request["opts"], facing
	)


## A district built after the warm paints none of the fixed shared art itself: its crossings, shell
## decor, awnings, signs over a door and loading zones' words are all keys the warm already cached.
func _district_asks_only_warm_keys(t: TestContext) -> void:
	var cache: Dictionary = PixelArt._cache
	var warm_keys := cache.keys()
	WorldGen.generate_district(7, "", Vector2.ZERO, t.world)
	var painted: Array = []
	for key: String in cache:
		if not warm_keys.has(key) and _fixed_shared(key):
			painted.append(key)
	t.check(painted.is_empty(), "the district painted shared art the warm lacks: %s" % [painted])


## Whether `key` is a texture the warm covers exactly: a crossing, a loading zone's word, a shell
## decoration or an awning or sign hung over a door (a podium segment or a road glyph depends on
## the seed, so only some are warm).
func _fixed_shared(key: String) -> bool:
	return (key.contains("crossing_painter") or key.contains("shell_decor_painter")
			or key.contains("road_text_painter")
			or (key.contains("awning_painter") and key.contains("overhang")))


## Each distinct road width of the config, running across or down, has a crossing and a lane glyph
## of its own size among the requests, asked once however many roads share it.
func _every_road_width_is_warmed(t: TestContext) -> void:
	WorldGenDistrictConfig.road_widths_across = [200.0, 260.0, 200.0, 200.0]
	WorldGenDistrictConfig.road_widths_down = [200.0, 200.0, 300.0, 260.0]
	WorldGenCurbConfig.enabled = false
	var requests := DistrictPrewarm.requests()
	var crossings := _counts_by_size(requests, "crossing_painter")
	t.check(
		crossings == { Vector2(200, 58): 32, Vector2(260, 58): 32, Vector2(300, 58): 32 },
		"one set of crossings per road width: %s" % crossings,
	)
	var glyphs := _counts_by_size(requests, "road_glyph_painter").keys()
	t.check(
		glyphs == [Vector2(80, 124), Vector2(110, 124), Vector2(130, 124)],
		"a lane glyph per road width: %s" % [glyphs],
	)
	_curbside_widths_are_warmed(t)


## With curbside parking on, a road with parking is 300 px of driving lanes (a crossing and a lane
## glyph of that width, wherever the config has none) and its parking lane has a crossing 145 px
## wide, with no lane glyph of its own.
func _curbside_widths_are_warmed(t: TestContext) -> void:
	WorldGenDistrictConfig.road_widths_across = [200.0, 200.0, 200.0, 200.0]
	WorldGenDistrictConfig.road_widths_down = [200.0, 200.0, 200.0, 200.0]
	WorldGenCurbConfig.enabled = true
	var requests := DistrictPrewarm.requests()
	var crossings := _counts_by_size(requests, "crossing_painter")
	t.check(
		crossings == { Vector2(200, 58): 32, Vector2(300, 58): 32, Vector2(145, 58): 32 },
		"crossings: the street's, the driving lanes' and a parking lane's: %s" % crossings,
	)
	var glyphs := _counts_by_size(requests, "road_glyph_painter").keys()
	t.check(
		glyphs == [Vector2(80, 124), Vector2(130, 124)],
		"a lane glyph for the street and the driving lanes only: %s" % [glyphs],
	)


## With loading zones on, the word LOADING is warmed for every way a lane faces, in every detail
## variant: 246 x 42 px (seven letters of the pixel font, 6 px a font pixel) reading along x, turned
## along y. With them off, or curbside parking off, no word is.
func _loading_words_are_warmed(t: TestContext) -> void:
	WorldGenCurbConfig.enabled = true
	WorldGenCurbConfig.loading = true
	var words := DistrictPrewarm.requests().filter(
		func(request: Dictionary) -> bool:
			var painter: Script = request["painter"]
			return painter.resource_path.get_file() == "road_text_painter.gd",
	)
	var asked := {}
	for request: Dictionary in words:
		t.expect_eq(request["opts"].get("text"), "LOADING", "the word warmed")
		var way := [request["facing"], request["size"], request["opts"].get("v")]
		asked[way] = true
	var want := {}
	for v in 8:
		want[[Vector2.UP, Vector2(246, 42), v]] = true
		want[[Vector2.DOWN, Vector2(246, 42), v]] = true
		want[[Vector2.LEFT, Vector2(42, 246), v]] = true
		want[[Vector2.RIGHT, Vector2(42, 246), v]] = true
	t.check(
		words.size() == 32 and asked.has_all(want.keys()),
		"the word for every facing and variant: %d requests, %s" % [words.size(), asked.keys()],
	)
	WorldGenCurbConfig.loading = false
	_no_word_is_warmed(t, "loading zones off")
	WorldGenCurbConfig.loading = true
	WorldGenCurbConfig.enabled = false
	_no_word_is_warmed(t, "curbside parking off")


func _no_word_is_warmed(t: TestContext, off: String) -> void:
	var left := _counts_by_size(DistrictPrewarm.requests(), "road_text_painter")
	t.check(left.is_empty(), "%s, yet words are warmed: %s" % [off, left])


## How many of `requests` the painter file `painter` paints at each size.
func _counts_by_size(requests: Array, painter: String) -> Dictionary:
	var out := {}
	for request: Dictionary in requests:
		if (request["painter"] as Script).resource_path.get_file() == painter + ".gd":
			out[request["size"]] = int(out.get(request["size"], 0)) + 1
	return out
