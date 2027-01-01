class_name CheckpointHardwareConfig
## Objects domain, where the still hardware at a checkpoint's arm stands and how big it is
## (`CheckpointHardware`), px, in the checkpoint's own frame. A `class_name` holder of `static var`s
## (ADR 0003), read as `CheckpointHardwareConfig.<name>`.

## How far a barrier on a road's edge keeps off the driving lanes: a car (110 wide) centred in a
## 100 px lane (a 200 px road's) reaches 5 px past it. A district's lanes are 170 px by default.
static var road_clear: float = 6.0
## A jersey barrier: how wide its foot is, how tall it stands, the longest it is made and the gap
## between two set end to end.
static var barrier_width: float = 20.0
static var barrier_height: float = 23.0
static var barrier_longest: float = 64.0
static var barrier_gap: float = 4.0
## The barriers along a road's edge, each `[middle (own y, from the arms' line), length]`: along the
## booth's side past the booth, and along the other side on the city's side of the arms.
static var exit_barriers: Array = [[-105.0, 60.0], [-173.0, 60.0]]
static var city_barriers: Array = [[250.0, 56.0], [184.0, 56.0], [118.0, 56.0]]
## The chain-link fence: how tall, how deep it stands, and how far behind the arms' line.
static var fence_height: float = 56.0
static var fence_depth: float = 4.0
static var fence_setback: float = 18.0
## No run of fence shorter than this is built: it would be a stub against what it runs to.
static var fence_shortest: float = 4.0
## How far past its pivot an arm's counterweight reaches: the boom is built to it and nothing stands
## where it swings.
static var weight_reach: float = 24.0
## The motor posts (the footprint of their base), the rest post between the lanes and a gate's two
## posts (their radius).
static var motor_post: Vector2 = Vector2(20.0, 22.0)
static var rest_post: Vector2 = Vector2(6.0, 12.0)
static var gate_post_radius: float = 6.0
