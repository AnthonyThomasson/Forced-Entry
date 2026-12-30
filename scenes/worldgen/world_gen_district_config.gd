class_name WorldGenDistrictConfig
## Tuning for a downtown district (DistrictSpawner, DistrictLayout, DistrictStreets): the streets
## and sidewalks between and round the 3 x 3 blocks, their lamps and clutter (the shells beyond them
## are `WorldGenShellConfig`). A
## `class_name` holder of `static var`s, read as `WorldGenDistrictConfig.<name>`; there is no
## instance and no autoload.

## The sidewalk round each block (px deep, past the block's edge: a tower's front wall stands on the
## block's edge, so this is the pavement in front of its door).
static var sidewalk: float = 80.0
## The asphalt of each road (px across it). `road_widths_across`: the four met going across the
## district, west to east, each running north-south. `road_widths_down`: the four met going down it,
## north to south, each running west-east. Four each. A road's two driving lanes are 170 px each,
## so a car (110 wide) or a van (125) has room in its own and to turn (`docs/parking.md` P14). A
## road wider than `tile_max` would be cut across, into two floors side by side, each marked as a
## road of its own: keep each at most that. A road with curbside parking takes
## `WorldGenCurbConfig.driving_width` instead, the same by default.
static var road_widths_across: Array[float] = [340.0, 340.0, 340.0, 340.0]
static var road_widths_down: Array[float] = [340.0, 340.0, 340.0, 340.0]
## A street floor is no larger than this on a side (px): a floor is lit as one item, and Godot
## lights an item with at most 15 point lights, so a floor the lamps of a whole block reach would
## drop some.
static var tile_max: float = 360.0
## A junction is cut into floors of at most this length (px) on a side instead, while curbside
## parking is on (`WorldGenCurbConfig.enabled`): a road built with parking is up to 630 across, and
## its junction is one floor, not four. Past 3D's cluster lights a floor has no budget of lights
## (`docs/lighting.md` L4-3D); each floor is a body of the twin space and a node, which is what a
## district pays for.
static var junction_tile_max: float = 720.0
## A junction arm's crossing and stop line take this much of the road (px, from the junction's
## edge); its lane glyph starts `glyph_gap` px past it and is `glyph_length` long. Nothing else
## stands on the crossing, nor on the sidewalk at either end of it.
static var crossing_reach: float = 58.0
static var glyph_gap: float = 16.0
static var glyph_length: float = 124.0
## The walkway graph (`DistrictWalkways`) runs this far (px) in from the curb. Keep it under
## `crossing_reach`, so a walk over a road stays inside its crossing, and under `sidewalk` less a
## tower's body (`WorldGenTowerConfig.podium_depth` and `margin`), so it never meets a tower.
static var walkway_inset: float = 40.0
## The street lamps along a block's sidewalks keep this far (px) from its corners.
static var lamp_corner_inset: float = 80.0
## The sidewalk clutter: one slot about every `clutter_every` px of a block's side, jittered by up
## to `clutter_jitter`, its centre `clutter_depth` px in from the curb; it stays
## `clutter_door_clear` px from a doorway.
static var clutter_every: float = 360.0
static var clutter_jitter: float = 70.0
static var clutter_depth: float = 36.0
static var clutter_door_clear: float = 70.0
## Sidewalk clutter keeps this far (px) from the clutter already placed.
static var clutter_gap: float = 6.0
