extends RefCounted
## AI domain: whether a walking civilian is getting anywhere (docs/civilians.md): read off where it
## gets to, not off what it asks of its legs.

## It makes headway while it covers this share of its own pace.
const CRAWL := 0.25
## Getting this far (px) from where it was ends a hold.
const FREE := 30.0

## How long (s) it may go without headway on this leg.
var _patience := 0.0
## Where it last made headway, and the seconds since.
var _mark := Vector2.INF
var _stalled := 0.0
## Where it has been held since, and for how long (s), over all its legs.
var _anchor := Vector2.INF
var _held := 0.0


## A new leg: its patience drawn from `rng` between `stall_time` and twice it, so two in each
## other's way do not give up at once.
func restart(rng: RandomNumberGenerator) -> void:
	_patience = CivilianTuning.stall_time * rng.randf_range(1.0, 2.0)
	_mark = Vector2.INF
	_stalled = 0.0


## Whether it has made no headway at its own `speed` (px/s) for its patience.
func stuck(here: Vector2, speed: float, delta: float) -> bool:
	var headway := speed * CivilianTuning.stall_time * CRAWL
	if _mark == Vector2.INF or here.distance_to(_mark) > headway:
		_mark = here
		_stalled = 0.0
		return false
	_stalled += delta
	return _stalled > _patience


## Whether it has been held about where it is for `hold_cap` s, whatever holds it; counted afresh
## after.
func held(here: Vector2, delta: float) -> bool:
	if _anchor == Vector2.INF or here.distance_to(_anchor) > FREE:
		_anchor = here
		_held = 0.0
		return false
	_held += delta
	if _held < CivilianTuning.hold_cap:
		return false
	_held = 0.0
	return true
