extends GameTest
## A district without lots seeds each road end's lane glyph as main did: by the index of the floor
## the glyph lies on, among every street floor of the layout. A road wider than `tile_max` is cut
## across into floors side by side, each ending at the junction with a glyph of its own; with lots
## on, the same glyph numbers come out wherever the lot-less tiling has that floor (#295).
## Re-pinned for #343: the roads that are not the wide ones are the district's 340 px, not 200.

const SEED := 1
## Wider than `WorldGenDistrictConfig.tile_max`, so the road's end is cut into two floors.
const WIDE := 500.0


func describe() -> Dictionary:
	return {
		"name": "Each floor cut from a wide road's end keeps its own glyph seed",
		"description": "A road wider than tile_max, lots off: every lane glyph's number is the "
			+ "one drawn from the glyph key of its own floor's index among the layout's streets.",
		"tags": ["worldgen", "district", "street", "glyph"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	# The plain grid: curbside parking has its own test (`worldgen/district_curbs`).
	s.switch(&"worldgen.curbs", false)
	s.set_static(WorldGenLotConfig, &"enabled", false)
	s.set_static(
		WorldGenDistrictConfig,
		&"road_widths_across",
		[340.0, WIDE, 340.0, 340.0] as Array[float],
	)
	s.set_static(
		WorldGenDistrictConfig,
		&"road_widths_down",
		[340.0, 340.0, WIDE, 340.0] as Array[float],
	)


func run(t: TestContext) -> void:
	var streets: Array = DistrictLayout.compute(SEED, "")["streets"]
	var wide_ends := 0
	var ends_of := {}
	for index in streets.size():
		var tile: Dictionary = streets[index]
		for glyph: Dictionary in tile["glyphs"]:
			var side: Vector2 = glyph["side"]
			var key := index * 4 + DistrictLayout.SIDES.find(side)
			var number := DistrictLayout.rng(SEED, "glyph", key).randi_range(7, 49)
			t.check(
				glyph["text"] == "%02d" % number,
				"floor %d's %s glyph reads %s, main seeds %02d" % [
					index,
					side,
					glyph["text"],
					number,
				],
			)
			if _is_wide(tile):
				var end := "%s %s" % [side, _line(tile, side)]
				ends_of[end] = ends_of.get(end, 0) + 1
				wide_ends += 1
	t.check(
		wide_ends >= 4,
		"premise: a wide road's end carries glyphs on several floors (%d)" % wide_ends,
	)
	var cut := ends_of.values().filter(func(count: int) -> bool: return count >= 2)
	t.check(not cut.is_empty(), "premise: a road end is cut into two floors with a glyph each")


## Whether the road floor `tile` is half of a wide road, cut across into two.
func _is_wide(tile: Dictionary) -> bool:
	var rect: Rect2 = tile["rect"]
	var across: float = rect.size.y if tile["along_x"] else rect.size.x
	return absf(across - WIDE * 0.5) < 0.5


## Where the end of `tile` at `side` lies: its coordinate along the road.
func _line(tile: Dictionary, side: Vector2) -> float:
	var rect: Rect2 = tile["rect"]
	return rect.end.dot(side.abs()) if side.x + side.y > 0.0 else rect.position.dot(side.abs())
