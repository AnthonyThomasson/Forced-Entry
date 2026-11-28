extends RefCounted
## AI domain: whether a walking civilian is getting anywhere (docs/civilians.md): read off where it
## gets to, not off what it asks of its legs.

## It makes headway while it covers this share of its own pace.
const CRAWL := 0.25

## How long (s) it may go without headway on this leg.
var _patience := 0.0
## Where it last made headway, and the seconds since.
var _mark := Vector2.INF
var _stalled := 0.0


## A new leg: its patience drawn from `rng` between `stall_time` and half again, so two in each
## other's way do not give up at once.
func restart(rng: RandomNumberGenerator) -> void:
	_patience = CivilianTuning.stall_time * rng.randf_range(1.0, 1.5)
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
