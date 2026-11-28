class_name CharacterCadenceConfig
## How often a coarse body's limbs are worked out (`body_cadence.gd`; scenes/character/). A
## `class_name` holder of `static var`s, read as `CharacterCadenceConfig.<name>`; there is no
## instance and no autoload.

## Physics frames between two steps of its pose.
static var pose_every: int = 2
## Physics frames between two sweeps of its hands and legs against what is near; 0 = it never
## sweeps. Above 0, a multiple of `pose_every`, so a sweep falls on a posed frame.
static var sweep_every: int = 0
