class_name VehicleSuspensionConfig
## A vehicle's suspension (`VehicleSuspension`, `docs/vehicles.md` V13): how high its hull clears
## the ground, how its four wheels' springs hold it there and how far it may lean. A `class_name`
## holder of `static var`s, read as `VehicleSuspensionConfig.<name>`; there is no instance and no
## autoload. Distances are px, angles rad.

## The underside of the 3D hull above the ground between the axles; it rises from the axles to the
## drawn sill (`VehicleMeshConfig.heights`) at the nose and the tail. Over a kerb (3 px) and the
## solver's speculative reach (1.5 px) with room left for the springs and the driving lean to dip
## the body, so the hull never meets a floor slab's side or a kerb. The skirt under it
## (`VehicleTwins`) stops what flies or rolls there.
static var clearance: float = 7.5
## The height between the axles the tilt cap is worked out from (`VehicleSuspension.cap_toward`):
## lower than `clearance`, so that the difference is room to dip in. Worked out from `clearance`
## instead, the cap would loosen and a lean could take the hull that much nearer a floor.
static var cap_clearance: float = 5.0
## The natural frequency (Hz) of the body on its springs, in heave, pitch and roll alike
## (`VehicleBody` sets its inertia so): how quickly it follows the ground. Soft enough that each
## spring's travel under the body's weight (gravity / (2 pi frequency)², 2.6 px) is most of a kerb.
static var frequency: float = 2.0
## The dampers' share of critical damping: under 1 it settles with a little overshoot.
static var damping: float = 0.5
## How far below its ride height (the body's origin level with the ground) a wheel still reaches the
## ground and so touches it: more than a kerb, so a vehicle straddling one has all four down.
static var droop: float = 5.0
## How far above a wheel's point the ground is felt for: above any kerb or climb a wheel meets.
static var feel_above: float = 12.0
## How far below a wheel's point a floor slab is felt for before the twin space's ground plane is
## asked instead: further than any floor lies under a wheel near enough to the plane to touch it, so
## the plane, which lies over the road, never stands in for a floor that is there.
static var feel_below: float = 20.0
## The most (px) what lies on a floor raises a wheel (`VehicleGround.rise_on_floor`): a dead body,
## however thick (`VehicleGround._body_under`), or a fallen door's leaf, however high it is propped.
static var bump_cap: float = 6.0
## The furthest (px) any part of a fallen body lies from the middle of its trunk: a body further
## than that and the vehicle's own reach is not asked how thick it is.
static var bump_reach: float = 100.0
## With a vehicle at work, one character in this many is asked each frame whether it lies dead and
## where (`VehicleGround`): a walk of them all in one frame costs about 0.14 ms with 117 dead. At 10
## a death, or a body thrown or moved, is known about 0.17 s later at most.
static var walk_share: int = 10
## The furthest the body may lean from upright, whichever way: more than a straddled kerb and the
## driving lean ask. Toward a way where an underside at `cap_clearance` would near level ground
## sooner the cap is lower (`VehicleSuspension.cap_toward`: by kind, pitch, roll and corner each
## their own). A blow at any height rocks it and no further.
static var tilt_cap: float = deg_to_rad(3.5)
## A lean this near its cap (rad) is at it: the springs are asked no further that way. 0.01 px at
## the hull's end, about 100 px out.
static var cap_slack: float = 0.0001
## A correction smaller than this in a step (px/s, the turn measured at the hull's end) is not
## written: a write wakes the body, and a vehicle settled on its springs must be let sleep.
static var still: float = 0.05
## Slower than this (px/s), with the springs balanced, is at rest: the speed is taken away.
static var creep: float = 0.25
## A body found this far (px) from where its own velocity took it in a step has been put there by a
## script: its dampers forget the ground they felt under it before.
static var jump: float = 8.0
