class_name DistrictPrewarm
## World Generation domain: the pixel-art requests every district shares, for `WorldGen.prewarm`.
## Objects builds them (`ObjectPrewarm`); this says which a district needs: the catalogue's rows
## and palette tones, the podium and fence cuts, the clutter's sizes, the plans' wall thicknesses,
## the road widths and the words painted on a road.


## The flat (`PixelArt.warm` with `"flat": true`) requests of every catalogued furniture piece's 3D
## art, so a 3D match paints none of it on the main thread: the pieces (a wood or fabric one in
## every tone a room's palette gives it), the podium and fence segments, the clutter and what the
## emptied pieces carry.
static func furniture_requests() -> Array:
	var rows: Array = ObjectDefinitions.keys().map(ObjectDefinitions.get_definition)
	var palettes := {}
	for material: String in ["wood", "fabric"]:
		palettes[material] = ArrangementDefinitions.palette_tones(material)
	var out := ObjectPrewarm.pieces(rows, palettes)
	out.append_array(_podium_requests())
	out.append_array(_fence_requests())
	out.append_array(_clutter_requests())
	out.append_array(ObjectPrewarm.carried(rows, ObjectDefinitions.get_definition))
	return out


## The podium segments' flat art: every length a tower plan's walls cut into, doorways included,
## `podium_depth` deep (the canonical frame whichever side it stands on).
static func _podium_requests() -> Array:
	var lengths: Array = []
	for key: String in TowerDefinitions.get_all():
		var plan := TowerDefinitions.get_plan(key)
		for length: float in TowerDressing.plan_segment_lengths(plan["rooms"], plan["openings"]):
			var size := Vector2(length, WorldGenTowerConfig.podium_depth)
			if not lengths.has(size):
				lengths.append(size)
	return ObjectPrewarm.segments(ObjectDefinitions.get_definition("podium"), lengths)


## The lot fence segments' flat art: every length a run is cut into (`LotFence`), at the depth
## the layout draws a run (`WorldGenLotConfig.fence_depth`).
static func _fence_requests() -> Array:
	var depth := WorldGenLotConfig.fence_depth
	var sizes := LotFence.lengths().map(
		func(length: float) -> Vector2: return Vector2(length, depth)
	)
	return ObjectPrewarm.segments(ObjectDefinitions.get_definition("lot_fence"), sizes)


## The clutter's flat art: each kind a recipe strews, at every size `RoomDresser` can scale it to
## (even px, one factor of `clutter_scale` for both sides, either way round).
static func _clutter_requests() -> Array:
	var out: Array = []
	for key: String in ArrangementDefinitions.clutter_keys():
		var definition := ObjectDefinitions.get_definition(key)
		if definition.is_empty():
			continue
		out.append_array(ObjectPrewarm.clutter(definition, _clutter_sizes(definition["size"])))
	return out


## Every size (`RoomDresser`: `base` times a factor of `clutter_scale`, each side rounded to an even
## px) a piece of `base` size can take, either way round. A side rounds to a new value where the
## factor crosses an odd px over it, so the sizes are those at the middle of each stretch of factors
## between two such crossings (sampling the factor at a fixed step would miss a narrow stretch).
static func _clutter_sizes(base: Vector2) -> Array:
	var scale := WorldGenDressConfig.clutter_scale
	var factors: Array[float] = [scale.x, scale.y]
	for side: float in [base.x, base.y]:
		for odd in range(1, int(side * scale.y) + 2, 2):
			var at: float = odd / side
			if at > scale.x and at < scale.y:
				factors.append(at)
	factors.sort()
	var sizes: Array = []
	for i in factors.size() - 1:
		var size := ((base * (factors[i] + factors[i + 1]) * 0.5 / 2.0).round() * 2.0)
		for turned in [size, Vector2(size.y, size.x)]:
			if not sizes.has(turned):
				sizes.append(turned)
	return sizes


## The requests (`PixelArt.warm`'s, flat) of the district's shared art: the street's decals and the
## structure's tiles.
static func requests() -> Array:
	var out := street_requests()
	out.append_array(structure_requests())
	return out


## The requests for the district's streets: its decals at each width a road tile can be, with its
## crossing and glyph lengths: each distinct config width of `WorldGenDistrictConfig` and, with
## curbside parking on, the driving width of a road with parking, plus the crossing over a parking
## lane; with loading zones on, their word besides.
static func street_requests() -> Array:
	var widths: Array = []
	for width: float in (
		WorldGenDistrictConfig.road_widths_across + WorldGenDistrictConfig.road_widths_down
	):
		if not widths.has(width):
			widths.append(width)
	var lanes: Array = []
	var words: Array = []
	if WorldGenCurbConfig.enabled:
		if not widths.has(WorldGenCurbConfig.driving_width):
			widths.append(WorldGenCurbConfig.driving_width)
		lanes.append(WorldGenCurbConfig.lane)
		if WorldGenCurbConfig.loading:
			words.append(DistrictLoading.WORD)
	return ObjectPrewarm.street(
		widths,
		WorldGenDistrictConfig.crossing_reach,
		WorldGenDistrictConfig.glyph_length,
		lanes,
		words,
	)


## The flat tile requests of the structure's 3D meshes: each catalogue floor and street tile and
## the wall cap of each thickness a house or tower plan fixes.
static func structure_requests() -> Array:
	var thicknesses := {}
	for key: String in HouseDefinitions.get_all():
		thicknesses[float(HouseDefinitions.get_plan(key)["wall_thickness"])] = true
	for key: String in TowerDefinitions.get_all():
		thicknesses[float(TowerDefinitions.get_plan(key)["wall_thickness"])] = true
	return ObjectPrewarm.structure(
		GeneralCatalog.FLOORS.values() + GeneralCatalog.STREET.values(),
		GeneralCatalog.WALL,
		thicknesses.keys(),
	)
