class_name NavSnaps extends RefCounted
## Navigation domain: what `NavBuilder.snap` has learned. The server scans every polygon of a map
## for the closest point to a point, and a decision's snapshot snaps the same room centres and spots
## again for each NPC, so an answer stands while the map's iteration does (the same answer the
## server gives; a re-bake starts the answers afresh). One per world (`NavState.snaps`), so what was
## learned dies with the world.

## Most answers kept per map before they are dropped to start afresh.
const KEPT := 4096
## Most maps whose answers are kept.
const MAPS_KEPT := 32

## Per map: { iteration (the map's when they were asked), points: { point: answer } }.
var _answers: Dictionary = {}


## `p` snapped onto `map`, from what was learned of it if it was asked again.
func closest(map: RID, p: Vector2) -> Vector2:
	var iteration := NavPlan.iteration(map)
	var kept: Dictionary = _answers.get(map, {})
	if kept.get("iteration", -1) != iteration or (kept["points"] as Dictionary).size() >= KEPT:
		if _answers.size() > MAPS_KEPT:
			_answers.clear()  # maps come and go with the avoid sweep: start afresh
		kept = { "iteration": iteration, "points": {} }
		_answers[map] = kept
	var points: Dictionary = kept["points"]
	if points.has(p):
		return points[p]
	var answer := NavPlan.closest(map, p)
	points[p] = answer
	return answer


## Whether anything learned of `map` is still kept: a test's read.
func holds(map: RID) -> bool:
	return _answers.has(map)


## Forget what was learned of `map` (it was freed).
func forget(map: RID) -> void:
	_answers.erase(map)


## Forget everything (the world is torn down).
func clear() -> void:
	_answers.clear()
