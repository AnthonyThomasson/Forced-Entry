class_name CharacterHitConfig
## The body as a hittable (scenes/character/): its flesh surface (material, penetration, colour),
## the hit zones and their damage share, and the front / flank / back angles. A
## `class_name` holder of `static var`s, read as `CharacterHitConfig.<name>`; there is no instance
## and no autoload.

## Material tag handed to the debris system; selects the blood chip style + tint.
static var flesh_material: String = "flesh"
## Resistance to being shot through, 0–100. Low: bullets tear through flesh.
static var flesh_penetration: float = 15.0
## Base color handed to debris styling; the "flesh" material re-tints chips blood-red, so
## this is only the color `get_surface()` reports.
static var flesh_color: Color = Color(0.85, 0.55, 0.5)
## (The zones a round strikes are the posture's bands of `BodyHeights.zones`.)
## How many body radii from where an AI aims a character still counts as the one it aims at (its
## shot goes to that body's torso).
static var aim_reach: float = 1.5
## The share of a round's damage each zone takes (melee, through `take_damage`, is not zoned).
static var zone_damage: Dictionary = { &"feet": 0.6, &"legs": 0.6, &"torso": 1.0, &"head": 2.0 }
## The side a round strikes: the angle (degrees) between the way back to the shooter and the
## shoulders' facing. Up to `side_front_deg` is the front, from `side_back_deg` the back, the flank
## between.
static var side_front_deg: float = 60.0
## From this angle (degrees) on, the round strikes the back.
static var side_back_deg: float = 120.0
