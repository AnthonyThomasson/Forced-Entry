extends RefCounted
## Pixel-art ROAD TEXT painter (Objects domain, private): a word painted along a lane (a loading
## zone's), a transparent layer over the asphalt: `opts.text` in the pixel font, in the middle of
## the canvas, faded and worn as a lane glyph is; no arrow. Canonical frame: the word reads toward
## +x, its letters' feet toward +y. Knobs: ObjectArtRoadGlyphConfig.text_scale (`opts.text_scale`),
## its paint ObjectArtBayConfig.zone_color (`opts.paint_color`) and the glyphs' wear (`glyph_*`,
## as `road_glyph_painter.gd` reads them); the painter takes its colours as given
## (`ObjectArt.AS_GIVEN`).

const Glyphs = preload("res://scenes/objects/art/glyphs.gd")
const Kit = preload("res://scenes/objects/art/paint_kit.gd")


## Paint the word `opts.text` onto `c`.
static func paint(c: PixelCanvas, _base: Color, _material: String, opts: Dictionary) -> void:
	var paint_color: Color = opts.get("paint_color", ObjectArtBayConfig.zone_color)
	var scale: int = opts.get("text_scale", ObjectArtRoadGlyphConfig.text_scale)
	var top := int((c.h - Glyphs.text_height(scale)) / 2.0)
	Glyphs.draw_centered(
		c, String(opts.get("text", "")), int(c.w / 2.0), top, Kit.ink(paint_color, scale)
	)
	Kit.age(c, opts, {
		"opacity": ObjectArtRoadGlyphConfig.glyph_opacity,
		"wear_chance": ObjectArtRoadGlyphConfig.glyph_wear_chance,
		"wear_depth": ObjectArtRoadGlyphConfig.glyph_wear_depth,
		"wear_scratches": ObjectArtRoadGlyphConfig.glyph_wear_scratches,
	})


## The canvas (px) the word `text` fills: along the way it reads by across it.
static func size_of(text: String) -> Vector2:
	var scale := ObjectArtRoadGlyphConfig.text_scale
	return Vector2(Glyphs.text_width(text, scale), Glyphs.text_height(scale))
