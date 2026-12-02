class_name ObjectArtBayConfig
## A parking lot's painted bay lines (street_marks.gd, street_mesh.gd; interface 2's `marks.bays`).
## A `class_name` holder of `static var`s, read as `ObjectArtBayConfig.<name>` (ADR 0003).

## The lines' paint and how solidly it covers the asphalt under it.
static var paint_color: Color = Color(0.9, 0.9, 0.87)
static var paint_opacity: float = 0.9
## How wide a slanted line is (px): the lot's own `line_width`, which the straight lines carry in
## their rects and a slanted one, a centre line, does not.
static var slant_width: float = 4.0
## Worn paint: how faded it is, the lengths its unbroken pieces run (px, from x to y), the gaps
## between them (px) and the share of the pieces after a line's first that are gone altogether.
static var worn_opacity: float = 0.4
static var worn_piece: Vector2 = Vector2(30.0, 70.0)
static var worn_gap: Vector2 = Vector2(10.0, 22.0)
static var worn_missing: float = 0.1
## The oil stains dripped in the bays of a worn piece of lot: from x to y of them.
static var worn_oil: Vector2i = Vector2i(1, 3)
