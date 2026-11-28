class_name CivilianTuning
## AI domain: tuning of a civilian's calm walk (docs/civilians.md). A `class_name` holder of
## `static var`s, read as `CivilianTuning.<name>`; there is no instance and no autoload.

## Each civilian's own pace, a share of its walk speed drawn between these.
static var pace_min: float = 0.4
static var pace_max: float = 0.7
## At a walkway node: the chance it stops, and for how long (s).
static var pause_chance: float = 0.25
static var pause_min: float = 1.5
static var pause_max: float = 4.0
## How near (px) a point of its way counts as reached.
static var arrive: float = 8.0
## How far (px) off its edge's line it goes to get round something: along a sidewalk (keep it under
## `WorldGenDistrictConfig.walkway_inset`, or the body's centre leaves the curb) and over a road
## (keep the line this far inside the crossing's strip).
static var stray: float = 38.0
static var crossing_stray: float = 15.0
## Another character ahead within `notice` px, nearer than `berth` px to its line, is steered round.
static var notice: float = 56.0
static var berth: float = 32.0
## Seconds without headway before it turns back.
static var stall_time: float = 2.0
