class_name NavRoutes
extends RefCounted
## Exact answers to `NavBuilder.route`, remembered by the public planning map and its two endpoints.
## A district's ring may supply the answer instead, so both maps' iterations validate every entry:
## either one re-baking starts the answers afresh. Only a ready map reaches this cache, and the
## final route after any ring-to-district fallback is what is kept. One per world
## (`NavState.routes`), so the answers die with the world; a map no world owns is answered uncached
## (`plain`).

## Most routes kept per map before its answers start afresh.
const KEPT := 4096
## Most maps whose routes are kept.
const MAPS_KEPT := 32

## How many path queries have been sent to the server (the process's); an observable of a cache
## miss.
static var server_queries := 0

## Public map RID -> `{ iteration: [district, ring], routes: { [from, to]: path } }`.
var _answers: Dictionary = {}


## The route on `map`, which no world owns (no ring, nothing remembered).
static func plain(map: RID, from: Vector2, to: Vector2) -> PackedVector2Array:
	server_queries += 1
	var path := NavPlan.path(map, from, to)
	return path if path.size() >= 2 else PackedVector2Array([from, to])


## The route the ring-first, district-fallback algorithm gives on `state`'s maps, from the memo
## when this exact question was answered while both supplying maps stood at the same iterations.
func route(
	state: NavState,
	map: RID,
	from: Vector2,
	to: Vector2,
) -> PackedVector2Array:
	var iteration := state.iterations(map)
	var kept: Dictionary = _answers.get(map, {})
	if kept.get("iteration", []) != iteration or (kept["routes"] as Dictionary).size() >= KEPT:
		if _answers.size() > MAPS_KEPT:
			_answers.clear()
		kept = { "iteration": iteration, "routes": {} }
		_answers[map] = kept
	var remembered: Dictionary = kept["routes"]
	var ends := [from, to]
	if remembered.has(ends):
		return (remembered[ends] as PackedVector2Array).duplicate()
	var asked := state.ring_for(map, ends)
	server_queries += 1
	var path := NavPlan.path(asked, from, to)
	if asked != map and not NavRing.keeps(asked, path, to):
		server_queries += 1
		path = NavPlan.path(map, from, to)
	var answer := path if path.size() >= 2 else PackedVector2Array([from, to])
	remembered[ends] = answer.duplicate()
	return answer


## Whether any route asked of `map` is still kept: a test's read.
func holds(map: RID) -> bool:
	return _answers.has(map)


## Forget a freed map's routes. Ring answers live under their public planning map's entry.
func forget(map: RID) -> void:
	_answers.erase(map)


## Forget everything (the world is torn down).
func clear() -> void:
	_answers.clear()
