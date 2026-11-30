extends RefCounted
## AI PERCEPTION sub-domain — the avoid routes `AgentEntry.slot_reach` carves bodies out of. An
## avoid map is made for a set of bodies (a hole at each) and the set is kept for the map while its
## world stands; an ask for a set whose every body stands within `TOLERANCE` px of a body of a kept
## one (and has as many) is answered on that set's avoid map, so bodies swaying a pixel or two, or
## another NPC asking about the same stack, never bake a map of their own: the bake is
## district-sized, ~100 ms of worker thread and an engine landing, and a hold asks every frame
## (`EntryApproach.tick_approach`).
## Static: it holds nothing of an entry; the kept sets are one store for every NPC (`_kept`).

## What keeps a store per navigation map and drops it with the map (`per_map`).
const EntryLayouts := preload("res://scenes/ai/perception/entry/entry_layouts.gd")
## How far (px) a body may stand off the one a kept map carved and still be that body: the grid
## the sets were keyed on (`AgentEntry.SLOT_STEP`).
const TOLERANCE := 4.0
## The most sets kept per map: an older one is let go (its avoid map is freed once nobody asks for
## it, `NavBuilder.avoid_idle_frames`).
const KEPT := 24

## Map RID -> `{ sets }`: the kept sets (`kept`).
static var _kept := {}
## How many sets have been made, on every map: the number in the next key. Never reset, so a key is
## never one an earlier set had, let go of or gone with its world (its avoid map may live on, and a
## new world may stand on the same map RID).
static var _serial := 0


## The way `from` → `to` on `map` with a body carved at each of `asked`, `radius` px round: what
## `NavBuilder.avoid_route` answers, on a kept set's avoid map for the same bodies, else a new one.
static func way_round(
	map: RID,
	asked: Array,
	radius: float,
	from: Vector2,
	to: Vector2,
) -> Dictionary:
	var bodies: Array = []
	for b: Vector2 in asked:
		if not bodies.any(func(c: Vector2) -> bool: return c.distance_to(b) <= TOLERANCE):
			bodies.append(b)
	var sets := kept(map)
	var made := _kept_for(sets, bodies)
	if made.is_empty():
		_serial += 1
		made = { "key": "bodies:%d" % _serial, "points": bodies.duplicate() }
		sets.append(made)
		if sets.size() > KEPT:
			sets.pop_front()
	elif sets[-1] != made:
		sets.erase(made)
		sets.append(made)  # The one asked for last is kept longest.
	var carve := {
		"key": made["key"],
		"holes": made["points"].map(
			func(b: Vector2) -> PackedVector2Array: return NavBuilder.body_hole(b, radius),
		),
	}
	# The hold asks every beat while it wants the map (`EntryApproach.tick_approach`): a set the
	# bodies have moved off before its bake's turn came is not baked.
	return NavBuilder.avoid_route(map, carve, from, to, true)


## The sets kept for `map`, each `{ key, points }`, the one asked for last at the end; none, and
## nothing kept, for a map with no planning region.
static func kept(map: RID) -> Array:
	return EntryLayouts.per_map(_kept, map).get_or_add("sets", [])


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
