class_name Hittable extends RefCounted
## Who a striker calls when it strikes a body (interface 3, the hittable contract): a character's
## surface, strike and damage live on its `health` component (`CharacterHealth`), every other thing
## (a piece, a wall, a door, a vehicle) implements the contract on itself. A striker (a projectile,
## an explosion, a vehicle's contact, a blow) asks `Hittable.of(body)` and calls
## `get_surface_at`, `get_surface`, `take_hit`, `take_damage` and `take_blast` on what it answers.


## What takes a blow struck at `body`: its `health` component when that is an object with a
## `take_hit` (a character's: it names no Character class, so General depends on no domain), else
## `body` itself.
static func of(body: Object) -> Object:
	if body != null and "health" in body:
		var held: Variant = body.get("health")
		if held is Object and (held as Object).has_method("take_hit"):
			return held
	return body


## Whether `body` has fallen: what takes its blows (`of`) says it `is_dead` (a character that has
## died). False for a body with no such state (a piece, a vehicle, a door, knocked down or not).
static func is_down(body: Object) -> bool:
	var taker := of(body)
	return taker != null and "is_dead" in taker and bool(taker.get("is_dead"))
