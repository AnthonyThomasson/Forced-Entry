extends GameTest
## The district's pre-warm (`DistrictPrewarm`, #318) asks for as many distinct textures of each
## painter as pinned, for the furniture, the structure and the streets, so a change to
## how the requests are put together cannot silently drop (or add) any. The numbers move with the
## catalogue, the house and tower plans and the road tunables.
## Re-pinned for #343: the config's road width is the driving width (340), so one road width is
## warmed, not two: crossings 64 (was 96), lane glyphs 1376 (was 2752).

## The distinct requests of each family, by painter file, at the default tunables.
const COUNTS := {
	"furniture": {
		"chair_painter": 7, "lamp_painter": 3, "plant_painter": 1, "sofa_painter": 27,
		"table_painter": 126, "shelf_painter": 132, "coat_rack_painter": 7,
		"counter_painter": 24, "cabinet_painter": 159, "appliance_painter": 27,
		"fixture_painter": 12, "rug_painter": 72, "decor_painter": 1292,
		"streetlight_painter": 12, "awning_painter": 6, "bed_painter": 54,
		"toilet_painter": 1, "bath_painter": 3, "office_chair_painter": 1,
		"car_painter": 2, "tech_painter": 12, "recliner_painter": 56, "clinic_painter": 8,
		"security_painter": 5, "hotplate_painter": 2, "shop_painter": 8,
		"noodle_painter": 7, "stock_painter": 2, "street_prop_painter": 19,
		"podium_painter": 19, "shell_decor_painter": 10, "item_painter": 352,
	},
	"structure": { "wall_painter": 1, "floor_painter": 14, "street_painter": 2 },
	"streets": { "road_text_painter": 32, "crossing_painter": 64, "road_glyph_painter": 1376 },
}


func describe() -> Dictionary:
	return {
		"name": "The pre-warm asks for the textures as pinned",
		"description": "The distinct furniture, structure and street requests of DistrictPrewarm, "
			+ "by painter, are as many as pinned.",
		"tags": ["worldgen", "art", "prewarm"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	_check(t, "furniture", DistrictPrewarm.furniture_requests())
	_check(t, "structure", DistrictPrewarm.structure_requests())
	_check(t, "streets", DistrictPrewarm.street_requests())


func _check(t: TestContext, family: String, requests: Array) -> void:
	var counts := _distinct_by_painter(requests)
	t.check(
		counts == COUNTS[family],
		"distinct %s requests by painter are %s, pinned %s: if the catalogue, a plan or a road "
			% [family, counts, COUNTS[family]]
			+ "tunable changed, update the number here",
	)


## How many different requests each painter file has among `requests`: two are the same when they
## ask for the same painter, size, colour, facing and options, whatever order the options are in.
func _distinct_by_painter(requests: Array) -> Dictionary:
	var seen := {}
	var out := {}
	for request: Dictionary in requests:
		var painter: String = (request["painter"] as Script).resource_path.get_file().get_basename()
		var opts: Dictionary = request["opts"]
		var names: Array = opts.keys()
		names.sort()
		var key := var_to_str([
			painter,
			request["size"],
			request["color"],
			request.get("facing", Vector2.DOWN),
			names.map(func(name: String) -> Array: return [name, opts[name]]),
		])
		if not seen.has(key):
			seen[key] = true
			out[painter] = int(out.get(painter, 0)) + 1
	return out
