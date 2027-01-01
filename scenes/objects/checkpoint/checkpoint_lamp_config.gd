class_name CheckpointLampConfig
## Objects domain, the sodium floodlights of a checkpoint and the stuttering tube over its tunnel
## mouth: their sizes (px), where they stand and the light each gives (interface 20). A
## `class_name` holder of `static var`s (ADR 0003), read as `CheckpointLampConfig.<name>`.

## A floodlight's post: its radius and height, and the arm reaching from it over the pavement.
static var post_radius: float = 3.5
static var post_height: float = 124.0
static var arm: float = 22.0
static var head: Vector2 = Vector2(20.0, 14.0)
static var lens: Vector2 = Vector2(14.0, 8.0)
## How far in from its wall face a lamp stands, and how far on the city's side of the arm's line
## (negative: past it) the booth's side lamp and the other one stand.
static var wall_in: float = 16.0
static var booth_side_behind: float = -100.0
static var other_side_behind: float = -60.0
## The tube: its length across the mouth, its depth and height, and how far past the mouth toward
## the city it hangs.
static var tube: Vector3 = Vector3(92.0, 5.0, 4.0)
static var tube_front: float = 3.0
## What each light declares (interface 20): `energy`, pool `radius` (px), the px above the floor
## (`lift`) its lamp hangs at, and its `rhythm`.
static var lights: Dictionary = {
	"flood": {
		"colour": "sodium", "energy": 0.9, "radius": 210.0, "lift": 112.0, "rhythm": [],
	},
	"tube": {
		"colour": "tube", "energy": 0.8, "radius": 130.0, "lift": 90.0,
		"rhythm": [[&"failing", 1.0]],
	},
	"sign": { "colour": "sodium", "energy": 0.5, "radius": 80.0, "lift": 90.0, "rhythm": [] },
}
## How far (px) toward the city of the tube and the sign their light stands.
static var tube_light_front: float = 30.0
static var sign_light_front: float = 30.0
