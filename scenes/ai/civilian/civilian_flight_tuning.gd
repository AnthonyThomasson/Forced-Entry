class_name CivilianFlightTuning
## AI domain: tuning of a civilian's flight from shooting (docs/civilians.md). A `class_name`
## holder of `static var`s, read as `CivilianFlightTuning.<name>`; there is no instance and no
## autoload. The calm walk's are `CivilianTuning`.

## How far off (px) a shot or a burst is heard.
static var hearing_range: float = 900.0
## How long (s) with nothing heard before it stands up and walks again.
static var quiet_time: float = 30.0
## A hit on itself is taken to come from this far (px) back along its way (less where a wall,
## door or piece stands nearer).
static var hit_back: float = 300.0
## A flight under way is started over only for a place this far round (rad, seen from the
## civilian) from the one it flees, that can see it, and no sooner than this (s) after it began:
## one gunman moving about never keeps it from setting off.
static var new_side: float = 1.0
static var settle_time: float = 1.5
## A hit from another side does not wait for `settle_time`, nor does a shot from close ahead:
## from within `ahead_range` (px), and more than `ahead_turn` (rad, seen from the civilian) round
## from the place it flees, or within the rest of a half turn of the way it is running.
static var ahead_turn: float = 2.0
static var ahead_range: float = 250.0
## Hiding spots are looked for this near (px, straight).
static var search_radius: float = 600.0
## The spots tried: this far apart (px) along a sidewalk.
static var spot_step: float = 48.0
## A spot is chosen by the px of its route the source sees, plus this share of the route's length.
static var length_weight: float = 0.25
## No route longer than this (px) is run.
static var route_cap: float = 1400.0
## The route's px seen are counted by a look every this far (px).
static var exposure_step: float = 40.0
## Once this many spots have qualified, the best of them is taken.
static var enough: int = 6
## The work a physics frame's searches share among all civilians (units: a ray is 1, a navmesh
## snap 3, a route 12).
static var units_per_frame: int = 240
## With no spot to be had it runs straight away this far (px).
static var straight_run: float = 500.0
