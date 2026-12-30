class_name WorldGenCheckpointConfig
## World Generation domain tuning: a district's security checkpoints (`DistrictCheckpoints`). A
## `class_name` holder of `static var`s, read as `WorldGenCheckpointConfig.<name>`; there is no
## instance and no autoload.

## Checkpoints at all: off, the ring of shells stays closed.
static var enabled: bool = true
## How many of the eight ends of the roads between blocks the seed opens (0 to 8).
static var count: int = 3
## How deep (px past the street's edge, where the shells begin) the barrier arms stand, the
## tunnel's mouth is, and how far the roofed tunnel runs past its mouth.
static var arm_depth: float = 290.0
static var mouth_depth: float = 600.0
static var tunnel: float = 500.0
## The building that closes a tunnel's end is this deep (px); the shells beside an opening reach as
## far as it does.
static var back: float = 100.0
## The line no fighter crosses lies this far (px) past the street's edge: on the city's side of the
## arms' posts and of the gate.
static var line_depth: float = 270.0
## The crossing in front of the arms begins this far (px) past the street's edge (its far side).
static var zebra_depth: float = 260.0
## Which side of the road the booth and the gate stand on: 1 the side of the lane out, -1 the other.
static var side: int = 1
## The booth: what the opening gains on its side (px), its footprint, how far past the street's
## edge its near face stands and how far past the driving lanes (an arm's motor post stands there).
static var booth_room: float = 46.0
static var booth: Vector2 = Vector2(46.0, 80.0)
static var booth_depth: float = 265.0
static var booth_gap: float = 28.0
## The pedestrian gate, between the booth and the wall: how wide its opening is (px) and how far
## past the street's edge it stands.
static var gate_width: float = 44.0
static var gate_depth: float = 305.0
