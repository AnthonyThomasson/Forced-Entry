class_name CheckpointMeshConfig
## Objects domain, the heights and lit strengths of a checkpoint's arm hardware (px), the picked
## look's. A `class_name` holder of `static var`s (ADR 0003), read as `CheckpointMeshConfig.<name>`.

## How tall the motor posts, the rest post between the lanes and the gate's posts stand.
static var motor_post_height: float = 36.0
static var rest_post_height: float = 36.0
static var gate_post_height: float = 56.0
## The booth: how tall its walls are, where its ribbed tin roof starts and its highest rib ends.
static var booth_walls: float = 58.0
static var roof_base: float = 60.0
static var roof_top: float = 66.5
## How bright the booth's windows glow.
static var window_glow: float = 0.9
## An arm's signal lamp: its knob's radius, height, and how far behind the arm's line (toward the
## city) it sits.
static var lamp_radius: float = 4.0
static var lamp_height: float = 40.0
static var lamp_back: float = 13.0
## The booth's light and an arm lamp's light, `[energy, radius px, height px]` (interface 20).
static var booth_light: Array = [0.7, 90.0, 36.0]
static var lamp_light: Array = [0.7, 55.0, 48.0]
## How many different wears a barrier and a fence are made in (drawn from a stream of their own).
static var wears: int = 3
## A boom's red and white stripes are each this long, and a fence's posts stand about this far
## apart.
static var stripe_length: float = 22.0
static var fence_post_gap: float = 16.0
