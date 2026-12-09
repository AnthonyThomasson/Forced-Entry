class_name ObjectArtBayConfig
## A parking lot's painted bay lines (street_marks.gd, street_mesh.gd; interface 30's `marks.bays`)
## and a loading zone's paint (`marks.zones`).
## A `class_name` holder of `static var`s, read as `ObjectArtBayConfig.<name>` (ADR 0003).

## The lines' paint and how solidly it covers the asphalt under it.
static var paint_color: Color = Color(0.9, 0.9, 0.87)
static var paint_opacity: float = 0.9
## The yellow of a loading zone's lines (as solid as fresh bay paint) and of its word.
static var zone_color: Color = Color(0.96, 0.86, 0.14)
## How wide a slanted line is (px) when its lot gives no `width` (a lot gives its own `line_width`).
static var slant_width: float = 4.0
## Worn paint: how faded it is, the lengths its unbroken pieces run (px, from x to y), the gaps
## between them (px) and the share of the pieces after a line's first that are gone altogether.
static var worn_opacity: float = 0.4
static var worn_piece: Vector2 = Vector2(30.0, 70.0)
static var worn_gap: Vector2 = Vector2(10.0, 22.0)
static var worn_missing: float = 0.1
## The oil stains dripped in the bays of a worn piece of lot: from x to y of them.
static var worn_oil: Vector2i = Vector2i(1, 3)
