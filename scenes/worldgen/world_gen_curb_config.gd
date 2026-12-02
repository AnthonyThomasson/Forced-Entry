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
