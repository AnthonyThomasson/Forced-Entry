class_name PhysicsDeformLookConfig
## How damage looks, for the Physics System: the fill's darkening and the chips a round that
## carried blood knocks off what it hits. A `class_name` holder of `static var`s, read as
## `PhysicsDeformLookConfig.<name>`; there is no instance and no autoload.

## The colour of the flesh chips thrown off a surface a bullet carried blood onto
## (`Physics.spawn_debris`).
static var blood_mark_color: Color = Color(0.55, 0.04, 0.05)
## Fill darkening -------------------------------------------------------------
## Max amount the fill color is darkened toward black at full accumulated damage.
static var darken_max: float = 0.35
## Accumulated damage at which fill darkening reaches `darken_max`.
static var darken_full: float = 100.0
