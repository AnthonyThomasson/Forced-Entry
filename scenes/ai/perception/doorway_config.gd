class_name DoorwayConfig
## AI domain tuning (ADR 0003): what a way through a doorway is laid from (`Doorways`), the same
## for every house and everyone in it: the stack's slots, the pie's arc, the corners, the short
## room and how far the doorway's view reaches (`docs/tactical-entry.md`).

## Distance (px) between neighbouring stack slots along the wall: clear of a neighbour's footprint
## (the 34 px hole a body at rest cuts in the steering map, plus room to spare), so a slot never
## lies in the hole of the member beside it.
static var stack_spacing := 44.0
## Distance (px) of a stack slot off the wall's centreline.
static var wall_standoff := 28.0
## Distance (px) from the threshold of the arc the point slices the pie from.
static var pie_radius := 100.0
## Angle steps on that arc.
static var pie_steps := 5
## Inset (px) of a corner point from the room's walls: where an entrant stops in a corner.
static var corner_inset := 40.0
## A room with a side under this (px) is too small for the team (about three bodies): two go in, the
## rest hold the stack side.
static var short_room := 150.0
## How far (px) out of a doorway its view reaches, along the rays from the room's far corners
## through the opposite jambs (stopped at walls): a walk keeps out of the view of every doorway into
## a room not clear for passing (E18).
static var door_view_depth := 450.0
