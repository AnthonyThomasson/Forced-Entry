class_name CheckpointPartConfig
## Objects domain, the tuning of a checkpoint's moving parts, its two barrier arms and its
## pedestrian gate (`scenes/objects/checkpoint/`): their times, their size and how they swing. Sizes
## are px, times seconds, angles radians. A `class_name` holder of `static var`s (ADR 0003), read as
## `CheckpointPartConfig.<name>`.

## Seconds an arm takes to lift from shut to open, or to come down.
static var arm_time: float = 0.95
## Seconds the gate takes to swing from shut to open, or back.
static var gate_time: float = 0.9
## How high (px above the floor) a boom's axis is, and how thick the boom is.
static var arm_height: float = 39.0
static var arm_thickness: float = 7.0
## How far a boom turns up from level.
static var arm_lift: float = 1.45
## How far outside its lane's outer edge a boom pivots (the middle of its motor post: the post
## then stands clear of a car centred in the narrowest lane), and how far short of the road's middle
## its tip rests.
static var pivot_out: float = 16.0
static var tip_gap: float = 4.0
## How far the gate's leaf swings, away from the city.
static var gate_swing: float = 1.6
## Where the leaf's underside and top are (px above the floor), and how thick it is.
static var gate_base: float = 4.0
static var gate_top: float = 48.0
static var gate_thickness: float = 5.0
## The unseen line: how deep it is across the opening, and how high it stands.
static var line_thickness: float = 32.0
static var line_height: float = 200.0
## Where the wall that holds vehicles at a shut arm starts above the floor.
static var stopper_base: float = 2.0
## How much wider (px) than what it sweeps a closing part watches for people and vehicles.
static var sweep_margin: float = 12.0
