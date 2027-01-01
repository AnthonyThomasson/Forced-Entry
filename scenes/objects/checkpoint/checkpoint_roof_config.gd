class_name CheckpointRoofConfig
## Objects domain, the sizes (px) of the dark roof over a checkpoint's tunnel: from the back of the
## portal's beam to past the tunnel's closed end, with ribs, open shafts and a low wall along each
## side. A `class_name` holder of `static var`s (ADR 0003), read as `CheckpointRoofConfig.<name>`.

## Its underside and its thickness.
static var height: float = 112.0
static var thickness: float = 10.0
## How far past each wall face of the opening it reaches.
static var over: float = 36.0
## How far past the closed end (`end_y`) it runs: over the building behind the tunnel, ending
## with the district's edge. Further would show as a never-seen black block in the player's view.
static var past_end: float = 100.0
## A rib every this far, its depth and height; an open shaft behind each, `shaft` wide and deep.
static var rib_step: float = 150.0
static var rib_depth: float = 10.0
static var rib_height: float = 4.0
static var shaft: Vector2 = Vector2(80.0, 30.0)
static var shaft_gap: float = 60.0
## The low wall along each side: how thick and how tall, and how far past the roof's edge it sits.
static var lip: Vector2 = Vector2(12.0, 22.0)
static var lip_out: float = 4.0
## The "EXIT" words on the roof: a font pixel's size (px), their height over the roof, and where
## they lie: how far behind the mouth's line on the beam; where they are too deep to fit on it (the
## district's east and west, their run across it), how far behind that line their near edge is,
## clear of the ledge; how far in from the lane's edge.
static var word_px: float = 2.0
static var word_up: float = 19.0
static var word_at: Vector3 = Vector3(14.0, 38.0, 30.0)
