class_name WorldGenCurbConfig
## World Generation domain tuning: a district's curbside parking (`DistrictCurbs`). A `class_name`
## holder of `static var`s, read as `WorldGenCurbConfig.<name>`; there is no instance and no
## autoload.

## Curbside parking at all: off, every road keeps its config width and no road has a lane.
static var enabled: bool = true
## How often each road draws each option, `[option, weight]`: `none` (the road as it is), `one`
## (a parking lane on one side), `both` (on both) or `cut_in` (a kerb extension on one side that
## bays are notched into). An outer road has a sidewalk on its block's side only, so it never
## draws `both`.
static var weights := [["none", 0.35], ["one", 0.3], ["both", 0.15], ["cut_in", 0.2]]
## A road with parking has this driving width (px), its two lanes together: each at least a van
## (125) and a margin. A road without keeps its `WorldGenDistrictConfig` width.
static var driving_width: float = 300.0
## A parked side adds this much (px) beside the driving lanes: a parking lane, or the kerb
## extension of a cut-in road.
static var lane: float = 145.0
## A parked side is cut into floors of at most this length (px), not `WorldGenDistrictConfig`'s
## `tile_max`: it is one lane wide, so a floor this long lies between the sidewalks' lamps of one
## block's side and the next, well under the budget of lights a floor may be lit by, and a block's
## side is one floor, not two (each floor is a body of the twin space and a node to light).
static var lane_tile_max: float = 720.0
## A junction is cut into floors of at most this length (px) on a side, while curbside parking is
## on: a road built with parking is up to 590 across, and its junction is one floor, not four. Past
## 3D's cluster lights a floor has no budget of lights (`docs/lighting.md` L4-3D); each floor is a
## body of the twin space and a node, which is what a district pays for. With parking off a
## junction is cut at `WorldGenDistrictConfig.tile_max`, as it was.
static var junction_tile_max: float = 720.0
## The length (px) of a curb bay of each variant along the curb: a compact (a car, tight), a
## standard (a car with room before and behind) and a large (a van). Each is `lane` across.
static var bay_lengths := { "compact": 250.0, "standard": 280.0, "large": 320.0 }
## How often each variant is drawn, `[variant, weight]`, past the one of each a parked side has
## where its run allows.
static var variant_weights := [["compact", 2.0], ["standard", 2.0], ["large", 1.0]]
## A bay keeps this far (px) past the crossing from a segment's junction end: the junction approach
## (the crossing's `crossing_reach` and this).
static var approach: float = 60.0
## How many bays stand side by side in a group, from x to y: a cut-in's notch is one group.
static var group_sizes := Vector2i(1, 3)
## How far apart (px) two groups of a parked side stand, from x to y: where a lamp or clutter may
## fall.
static var gaps := Vector2(80.0, 180.0)
## A bay keeps this far (px) from a driveway's mouth, a door zone and what its door band meets.
static var margin: float = 20.0
## How far (px) a bay's door band reaches over the sidewalk past the curb: a car's kerb-side door
## (54.06 out) and the stand point of whoever steps out lie within it. No lamp or clutter stands in
## it, and no bay has a tower's body in it (a podium nearer than this stops the door).
static var door_band: float = 55.0
## A bay's painted line is this wide (px), centred on the bay's end.
static var line_width: float = 4.0
