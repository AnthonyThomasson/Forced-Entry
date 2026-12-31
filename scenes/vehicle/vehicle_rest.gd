extends RefCounted
## Vehicles domain: whether a vehicle stands, and since when (docs/vehicles.md V10). A nudge is no
## movement: resting, it is under way only from `nudge_speed` or past `nudge_slack` px from where it
## came to rest; under way, until it is slower than `stop_speed`, where it rests anew.

## When it last moved (`GameClock` seconds); -INF until it first moves.
var _moved_at := -INF
## Where it came to rest (plan px; INF while under way, and until first told) and where it was
## told to be last.
var _rest_at := Vector2.INF
var _seen_at := Vector2.INF


## It goes at `pace` (px/s) and stands at `at`. Set down somewhere else with no speed, it rests
## there.
func note(pace: float, at: Vector2) -> void:
	var slack := VehicleDriveConfig.nudge_slack
	var stopped := pace < VehicleDriveConfig.stop_speed
	# A jump from one telling to the next that no speed makes: it was set there.
	var placed := stopped and _seen_at != Vector2.INF and at.distance_to(_seen_at) > slack
	var under_way := _rest_at == Vector2.INF and _moved_at > -INF
	var away := _rest_at != Vector2.INF and at.distance_to(_rest_at) > slack
	_seen_at = at
	if not placed and (under_way or away or pace >= VehicleDriveConfig.nudge_speed):
		_moved_at = GameClock.seconds()
		_rest_at = at if stopped else Vector2.INF
	elif placed or _rest_at == Vector2.INF:
		_rest_at = at


## How long it has stood still (game s): 0 while it is under way, INF when it has never moved.
func still_for() -> float:
	return 0.0 if _rest_at == Vector2.INF else GameClock.seconds() - _moved_at
