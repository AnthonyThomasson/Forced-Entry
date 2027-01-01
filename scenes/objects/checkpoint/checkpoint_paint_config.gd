class_name CheckpointPaintConfig
## Objects domain, the colours only a checkpoint's far end, sign and floodlights wear; the paints
## and materials they share with the arm hardware are `CheckpointArtConfig`'s. A `class_name`
## holder of `static var`s (ADR 0003), read as `CheckpointPaintConfig.<name>`.

## The dark roof.
static var roof: Color = Color(0.23, 0.22, 0.23)
## The shade of the open shafts in the roof.
static var void_dark: Color = Color(0.24, 0.22, 0.22)
## The lit things' colours.
static var cream: Color = Color(0.95, 0.85, 0.55)
static var sodium: Color = Color(1.0, 0.66, 0.24)
static var tube: Color = Color(0.72, 1.0, 0.82)
static var cyan: Color = Color(0.3, 0.95, 1.0)
