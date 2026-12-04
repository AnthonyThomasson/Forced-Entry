extends RefCounted
## AI domain: how a walking civilian keeps out of others' way (docs/civilians.md), NPCs not minding
## civilians. Every few frames it looks for a living character just ahead and, while one is there,
## bends its step to the side away from it (head on: to its own right) where its lane has the room.
## With no room there it waits for one that is walking (to go round it, or to draw ahead), and goes
## round one that stands by its other side. It never walks on into someone it is up against: its
## push would put them off the sidewalk. Two that wait for each other with no way by do not stand
## it out: one gives way (`gives_way`).

const Crowd := preload("res://scenes/ai/civilian/civilian_crowd.gd")
## Frames between two looks.
const LOOK_EVERY := 3
## How hard the step bends aside (1 = at 45 degrees).
const BEND := 1.5
## Another within this (px) of its line is head on.
const HEAD_ON := 3.0
## Up against another: this near (px, centre to centre: two bodies and a little), and stepping
## within 60 degrees of straight at it.
const TOUCH := 31.0
const INTO := 0.5
## Another slower than this (px/s) stands.
const STANDING := 5.0
## Frames it presses on for, minding no one, once told to (`press_on`).
const PRESS := 240
## Frames two civilians wait for each other, neither with room to get by, before one gives way.
const STANDOFF := 60
## Frames one that gave way holds to its new way: whoever then stands it off gives way in turn, so
## those queued behind the first back out too.
const HOLDS := 240
## A bent step is taken only while its lane is free this far (px) along it.
const PROBE := 8.0

## The side the step bends to: 1 its right, -1 its left, 0 none.
var _push := 0.0
## Whether it waits for the one ahead, and whether that one is pausing at a node.
var _halt := false
var _queued := false
## Frames to the next look, and still to press on for.
var _look_in := 0
var _pressing := 0
## The unit way to each it is up against.
var _against := PackedVector2Array()
## The one it waits for, or null.
var _waits_for: Node2D = null
## Frames it and that one have waited for each other, and frames it still holds to its way.
var _standoff := 0
var _holds := 0


## Spread the looks of many civilians over the frames.
func stagger(walk_seed: int) -> void:
	_look_in = posmod(walk_seed, LOOK_EVERY)


## Whether it waits behind one that is pausing at a node, and so will move on by itself.
func queued() -> bool:
	return _halt and _queued


## Held too long: walk on for `PRESS` frames, whoever is in the way.
func press_on() -> void:
	_pressing = PRESS
	_halt = false


## Whether it waits, with no way by, for `other`.
func waits_for(other: Node2D) -> bool:
	return _halt and _waits_for == other


## Whether it holds to its way, having given way a moment ago.
func holds_its_way() -> bool:
	return _holds > 0


## Whether `character` is to give way now to the one it stands off: the two have waited for each
## other `STANDOFF` frames, and of the two it is the one that does not hold to its way (neither or
## both holding: the later of the two among the world's bodies). It holds to the way it takes next
## for `HOLDS` frames, and looks afresh.
func gives_way(character: Node2D) -> bool:
	# The one waited for may be gone since the last look.
	var other: Node = _mind_of(_waits_for) if _halt and is_instance_valid(_waits_for) else null
	if other == null or not other.waits_for(character):
		_standoff = 0
		return false
	_standoff += 1
	var theirs: bool = other.holds_its_way()
	var mine := (theirs if theirs != (_holds > 0)
			else character.get_index() > _waits_for.get_index())
	if _standoff < STANDOFF or not mine:
		return false
	_standoff = 0
	_holds = HOLDS
	_halt = false
	_look_in = 0
	return true


## `want` (a unit step) bent round whoever is ahead of `character`, or ZERO to wait. `lane` is the
## lane it walks (`civilian_lane.gd`), null off the graph: nothing then limits the side.
func round_others(character: Node2D, want: Vector2, lane: RefCounted) -> Vector2:
	_holds = maxi(_holds - 1, 0)
	if _pressing > 0:
		_pressing -= 1
		return want
	if _look_in <= 0:
		_look_in = LOOK_EVERY
		_look(character, want, lane)
	_look_in -= 1
	var step := _bent(character, want, lane)
	if not _walks_into(step):
		return step
	# Up against someone: straight aside, past them, where there is room and no one that way.
	var aside := want.rotated(PI * 0.5) * _push
	if _halt or _push == 0.0 or _walks_into(aside):
		return Vector2.ZERO
	if lane != null and not lane.is_clear_at(character.global_position + aside * PROBE):
		return Vector2.ZERO
	return aside


## Whether `step` goes on into someone it is up against. Asked of every step, mostly with no one
## there, so a plain pass.
func _walks_into(step: Vector2) -> bool:
	for way in _against:
		if step.dot(way) > INTO:
			return true
	return false


## `want` bent to the side settled on, or ZERO to wait.
func _bent(character: Node2D, want: Vector2, lane: RefCounted) -> Vector2:
	if _halt:
		return Vector2.ZERO
	if _push == 0.0:
		return want
	var step := (want + want.rotated(PI * 0.5) * _push * BEND).normalized()
	if lane != null and not lane.is_clear_at(character.global_position + step * PROBE):
		# No farther aside: hold the line it is on, alongside the edge.
		return lane.along() * signf(want.dot(lane.along()))
	return step


## Settle which way to bend from the nearest living character ahead, or whether to wait.
func _look(character: Node2D, want: Vector2, lane: RefCounted) -> void:
	var here := character.global_position
	var right := want.rotated(PI * 0.5)
	var other := _scan(character, want)
	_halt = false
	_push = 0.0
	if other == null:
		return
	var off := (other.global_position - here).dot(right)
	var side := -signf(off) if absf(off) > HEAD_ON else 1.0
	# How far aside takes it `berth` clear of the other on a side.
	if _room(here, want, right * side, CivilianTuning.berth + off * side, lane):
		_push = side
		return
	var walking: bool = other.movement.velocity.length() > STANDING
	if not walking and _room(here, want, -right * side, CivilianTuning.berth - off * side, lane):
		_push = -side
		return
	_halt = here.distance_to(other.global_position) < CivilianTuning.notice
	_queued = _pauses(other)
	_waits_for = other


## Whether `other` is a civilian pausing at a node.
func _pauses(other: Node2D) -> bool:
	var mind := _mind_of(other)
	return mind != null and mind.pausing()


## The civilian controller of `other`, or null when it is no civilian.
func _mind_of(other: Node2D) -> Node:
	for child in other.get_children():
		if child.has_method("pausing"):
			return child
	return null


## Whether the lane is free `aside` px to `side` of `here`.
func _room(here: Vector2, want: Vector2, side: Vector2, aside: float, lane: RefCounted) -> bool:
	return lane == null or lane.is_clear_at(here + side * aside + want * PROBE)


## One pass over the living characters near it: notes the unit way to each it is up against
## (`_against`) and returns the nearest in its way (`want`), or null. Only the few about it are
## read (`civilian_crowd.gd`), as every walking civilian looks and a district holds a hundred.
func _scan(character: Node2D, want: Vector2) -> Node2D:
	var here := character.global_position
	var right := want.rotated(PI * 0.5)
	# No farther off than this is anyone up against it or in its way.
	var reach := maxf(TOUCH, Vector2(CivilianTuning.notice, CivilianTuning.berth).length())
	var best: Node2D = null
	var best_ahead: float = CivilianTuning.notice
	_against = PackedVector2Array()
	for other: Node2D in Crowd.near(character, reach):
		var rel := other.global_position - here
		if absf(rel.x) > reach or absf(rel.y) > reach or other == character or other.health.is_dead:
			continue
		if here.distance_to(other.global_position) < TOUCH:
			_against.append(here.direction_to(other.global_position))
		var ahead := rel.dot(want)
		if ahead > 0.0 and ahead < best_ahead and absf(rel.dot(right)) < CivilianTuning.berth:
			best = other
			best_ahead = ahead
	return best
