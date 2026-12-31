class_name CheckpointPortalConfig
## Objects domain, the sizes (px) of a checkpoint's concrete tunnel portal: its two posts at the
## opening's wall faces, the beam over the mouth, the hazard stripes and rust ledge on it and the
## dark spilling out of it. Depths are from the mouth's line, +y toward the city. A `class_name`
## holder of `static var`s (ADR 0003), read as `CheckpointPortalConfig.<name>`.

## A post's width across the road and depth along it, and how far its near face stands past the
## mouth toward the city.
static var post: Vector2 = Vector2(32.0, 34.0)
static var post_front: float = 8.0
## How far a post stands over the roof, and into the pavement past the wall face it flanks.
static var post_over: float = 12.0
static var post_in: float = 1.0
## The beam over the mouth: how far past each wall face it reaches, its depth, its far edge past
## the mouth, its underside below the roof and its height.
static var beam_over: float = 10.0
static var beam_depth: float = 24.0
static var beam_front: float = 2.0
static var beam_drop: float = 8.0
static var beam_height: float = 22.0
## A hazard stripe's width, and the stripes' depth.
static var stripe: float = 24.0
static var stripe_depth: float = 8.0
## The rust ledge behind the beam: its depth, its underside above the roof's underside, its height.
static var ledge: Vector3 = Vector3(12.0, 8.0, 10.0)
## The chips worn off the posts and the beam's top, from a stream of their own.
static var chips: int = 6
## The dark patches on the road at the mouth: the radius of the widest and the strength of each.
static var shade_radius: float = 60.0
static var shade_strength: float = 0.75
