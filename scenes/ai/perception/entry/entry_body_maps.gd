extends RefCounted
## AI PERCEPTION sub-domain — the avoid routes `Doorways.slot_reach` carves bodies out of, a part
## `Doorways` holds as `body_maps`. An avoid map is made for a set of bodies (a hole at each) and
## the set is kept, for everyone in the house; an ask for a set whose every body stands within
## `TOLERANCE` px of a body of a kept one (and has as many) is answered on that set's avoid map, so
## bodies swaying a pixel or two, or another NPC asking about the same stack, never bake a map of
## their own: the bake is district-sized, ~100 ms of worker thread and an engine landing, and a hold
## asks every frame (`EntryApproach.tick_approach`).
## It holds no reference to the doorways that hold it; the kept sets die with them.

## How far (px) a body may stand off the one a kept map carved and still be that body: the grid
## the sets were keyed on (`Doorways.SLOT_STEP`).
const TOLERANCE := 4.0
## The most sets kept: an older one is let go (its avoid map is freed once nobody asks for
## it, `NavBuilder.avoid_idle_frames`).
const KEPT := 24

## How many sets have been made, by every house's: the number in the next key. A count, not a store,
## and static because a key must be its set's alone among all who ask a planning map for avoid
## routes: two `Doorways` may stand on one map (and a new world on the map RID of one gone, whose
## avoid map may live on), and `NavBuilder.avoid_route` answers a key it has with the holes first
## given. Never reset, so no key is ever given to a second set.
static var _serial := 0

## The kept sets, each `{ key, points }`, the one asked for last at the end.
var _sets: Array = []


## The way `from` → `to` on `map` with a body carved at each of `asked`, `radius` px round: what
## `NavBuilder.avoid_route` answers, on a kept set's avoid map for the same bodies, else a new one.
## {} (and nothing kept) for a map with no planning region.
func way_round(
	map: RID,
	asked: Array,
	radius: float,
	from: Vector2,
	to: Vector2,
) -> Dictionary:
	if NavWorld.on(map) == null:
		return {}
	var bodies: Array = []
	for b: Vector2 in asked:
		if not bodies.any(func(c: Vector2) -> bool: return c.distance_to(b) <= TOLERANCE):
			bodies.append(b)
	var made := _kept_for(_sets, bodies)
	if made.is_empty():
		_serial += 1
		made = { "key": "bodies:%d" % _serial, "points": bodies.duplicate() }
		_sets.append(made)
		if _sets.size() > KEPT:
			_sets.pop_front()
	elif _sets[-1] != made:
		_sets.erase(made)
		_sets.append(made)  # The one asked for last is kept longest.
	var carve := {
		"key": made["key"],
		"holes": made["points"].map(
			func(b: Vector2) -> PackedVector2Array: return NavBuilder.body_hole(b, radius),
		),
	}
	# The hold asks every beat while it wants the map (`EntryApproach.tick_approach`): a set the
	# bodies have moved off before its bake's turn came is not baked.
	return NavBuilder.avoid_route(map, carve, from, to, true)


## The kept sets, each `{ key, points }`, the one asked for last at the end.
func kept() -> Array:
	return _sets


## The set of `sets` each of `bodies` stands within `TOLERANCE` of one of (one body each), or {}.
static func _kept_for(sets: Array, bodies: Array) -> Dictionary:
	for i in range(sets.size() - 1, -1, -1):
		var points: Array = sets[i]["points"]
		if points.size() == bodies.size() and _matches(points, bodies):
			return sets[i]
	return {}


## Whether every body of `bodies` is within `TOLERANCE` of a distinct one of `points`.
static func _matches(points: Array, bodies: Array) -> bool:
	var free: Array = points.duplicate()
	for b: Vector2 in bodies:
		var at := -1
		var best := TOLERANCE
		for j in free.size():
			var d := b.distance_to(free[j])
			if d <= best:
				best = d
				at = j
		if at < 0:
			return false
		free.remove_at(at)
	return true
