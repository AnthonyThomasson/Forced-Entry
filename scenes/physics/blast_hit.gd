class_name BlastHit
extends RefCounted
## What one burst does to one body: the packet a grenade's burst hands a body's `take_blast`
## (interface 3), as a striker hands `take_hit` a `HitInfo`. The burst fills it in; the body decides
## what each part does to it and says what it did in `struck` and `shoved`. A new one does nothing.
## Holds no Projectile or Character types (`source` is a plain Node), so Physics stays a leaf
## domain.

## The blast's strike (a `HitInfo` with no speed and no height); null when the burst deals none.
var strike: HitInfo = null
## The shove (`apply_impulse` units) before the body's own cap. 0 shoves no character; a thing is
## still pushed, by nothing, and counts as `shoved`.
var impulse := 0.0
## The speed (px/s) the shove gives the body at most: it caps `impulse` at its mass x this.
var max_speed := INF
## The seconds the flash blinds a body that faces the burst; its own facing scales them.
var blind := 0.0
## The seconds the bang deafens it.
var deaf := 0.0
## What a burst point blank hurts besides its strike.
var damage := 0.0
## The burst point (plan).
var from := Vector2.ZERO
## The burst's height (px above the floor): where a shove lands.
var height := 0.0
## The unit way from the burst to the body: the way the shove goes.
var away := Vector2.RIGHT
## The thrower (null when gone).
var source: Node = null
## Set by the body: it took the strike.
var struck := false
## Set by the body: it is a thing the shove sets moving (a piece, a door, a vehicle), which the
## burst's fragments outrun.
var shoved := false


## The shove a body of `mass` takes: `impulse`, capped so it leaves at `max_speed` at most.
func shove_for(mass: float) -> Vector2:
	return away * minf(impulse, mass * max_speed)


## What the burst does to a body that is a thing (a piece, a door, a vehicle): its strike
## (`take_hit`) when the burst deals one, then its shove, capped by its `get_mass()`, at the burst's
## height (`Knockback.push`: a piece struck high leans and tips, one struck low slides). Sets
## `struck` and `shoved`.
func strike_and_shove(body: Object) -> void:
	if strike != null:
		body.call(&"take_hit", strike)
		struck = true
	Knockback.push(body, shove_for(float(body.call(&"get_mass"))), Vector2.ZERO, height)
	shoved = true
