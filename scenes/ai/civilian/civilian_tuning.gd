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
## How near (px) a point of its way counts as reached (small: a corner cut is a body rubbing what it
## goes round).
static var arrive: float = 3.0
## How far (px) off a sidewalk edge's line it may go to get round something (keep it under
## `WorldGenDistrictConfig.walkway_inset`, or the body's centre leaves the curb).
static var stray: float = 38.0
## How far (px) off a sidewalk edge's line, on the road's side, one shut in between two seals goes
## to get round one (past `walkway_inset`: over the curb).
static var escape_out: float = 76.0
## Each way along an edge keeps to its own right, this far (px) from the other's way.
static var apart: float = 34.0
## Over a road, how far off the line it may go toward the block (`crossing_in`) and toward the
## junction (`crossing_out`): both inside the crossing's strip (`walkway_inset` and
## `crossing_reach` of `WorldGenDistrictConfig`); the two ways over lie about the middle of those.
static var crossing_in: float = 15.0
static var crossing_out: float = 38.0
## Another character ahead within `notice` px, nearer than `berth` px to its line, is steered round.
static var notice: float = 56.0
static var berth: float = 32.0
## Seconds without headway before it turns back.
static var stall_time: float = 4.5
## Held about one spot this long (s), by anything, it turns back.
static var hold_cap: float = 20.0
