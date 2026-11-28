extends Node2D
## Character HANDS layer. Owns the hand geometry (collision-resolved so hands rest on
## walls/objects), the punch animation (a tween per swing) and the punch hit detection
## (a shape query at the fist's raw punch position). The character sets `facing` and calls
## `punch(hand)`; visuals read `hand_position()` / `hand_radius`. WHICH hand punches and WHEN
## is decided by the held Item + the controller — this layer only animates and detects the
## swing it is told to. The rest pose follows the character's pose (the stance the held item asks
## for, trailing the aim, swinging with the walk, kicked back by recoil).

## Emitted when the extended fist overlaps a body. `hand_index` is 0 (left) or 1 (right);
## `damage` is the range-of-motion-scaled punch damage dealt (0 at point-blank, up at full reach).
signal punched(hand_index: int, body: Node, damage: float)

## The shared near-solid gate and reused queries (typed here by its script).
const Sweep = preload("res://scenes/character/body/body_sweep.gd")
## Extra px on the gate's radius for what rides on a hand's reach: its rest lateral (up to 15), the
## gait's swing (16), recoil and waver.
const REST_SLACK := 32.0
## The melee strike a punch lands (shared with the kick).
const Strike = preload("res://scenes/character/body/body_strike.gd")
## Punch tween durations (s): the fist extends, then retracts. The extend time also
## normalizes the swing-speed factor, so a full-speed extend counts as a full-power hit.
const PUNCH_EXTEND_TIME := 0.07
const PUNCH_RETRACT_TIME := 0.11

## Hand geometry (all in pixels, in the character's local space).
## Size of each hand circle.
@export var hand_radius: float = 4.0
## Gap between the body edge and where a punch's reach starts: a full swing lands the fist
## `punch_gap + reach` beyond the body edge, wherever the hand rests (its stance).
@export var punch_gap: float = 5.5

## Facing unit vector, set by the character each frame.
var facing := Vector2.RIGHT
## Per-hand extension, 0 (resting) .. 1 (fully punched), driven by tweens.
var _punch := [0.0, 0.0]
## Per-hand extension from the previous physics frame, for the swing-speed estimate.
var _prev_punch := [0.0, 0.0]
## Per-hand extension speed (units/s), recomputed each physics frame. Its magnitude, scaled
## to 0..1 by PUNCH_EXTEND_TIME, is the swing's "range of motion" — how hard the fist is moving.
var _punch_speed := [0.0, 0.0]
## Current punch reach (from the held item's reach), updated in _physics_process.
var _current_reach := 28.0
## Per-hand collision-resolved local positions, recomputed each physics frame (a coarse body's, on
## its posed frames) so the hands rest against walls/objects instead of clipping through. Read via
## hand_position().
var _hand_pos := [Vector2.ZERO, Vector2.ZERO]
## Per hand, how far the last sweep held it back from its rest place: what a frame with no sweep due
## (a coarse body's, `body_cadence.gd`) keeps it back by.
var _held_back := [Vector2.ZERO, Vector2.ZERO]
## The held weapon's tempo (1 = a fist's) for the swing under way: it stretches both times.
var _tempo := 1.0
## Hit-detection state for the current swing.
## True for the whole swing (extend + retract); gates hit polling.
var _attack_active := false
## Hand the fist is tracking this swing.
var _active_hand := 0
## Bodies already reported this swing (dedup).
var _hit_bodies := {}
## The character-owned shared near-solid gate and reused sweep queries, set by `anatomy.attach()`.
var sweep: Sweep

## Character (Node2D plan handle) — body radius + held item.
@onready var _character := get_parent()


func _ready() -> void:
	# Seed the resolved-hand cache so the first drawn frame isn't at the body center.
	for hand in [0, 1]:
		_hand_pos[hand] = _raw_hand_position(
			hand, _character.inventory.current_item(), _character.posture.hand_ahead(),
		)


func _physics_process(delta: float) -> void:
	if _character.is_dead:
		return  # The fallen body's fists are the ragdoll's.
	var cadence = _character.anatomy.cadence
	if not cadence.posed and not _attack_active:
		return  # The pose the hands rest on has not been stepped (a coarse body).
	# Track the current reach from the held item.
	var item: Item = _character.inventory.current_item()
	if item:
		# A butt makes up the rest.
		_current_reach = maxf(item.reach - item.strike.forward() - item.strike.short, 0.0)

	# Estimate each hand's extension speed (units/s) for the range-of-motion punch factor,
	# then resolve each hand against walls/objects so it rests on the surface, not clipping.
	var ahead: float = _character.posture.hand_ahead()
	var clear := sweep.is_clear()
	var swept: bool = cadence.swept or _attack_active
	var origin := Vector2.ZERO
	var fist := 0.0
	if swept and not clear:
		origin = _character.global_position
		fist = BodyHeights.contact(&"fist", _character.posture.pose())
	for hand in 2:
		_punch_speed[hand] = (_punch[hand] - _prev_punch[hand]) / delta if delta > 0.0 else 0.0
		_prev_punch[hand] = _punch[hand]
		var raw := _raw_hand_position(hand, item, ahead)
		if clear:
			_held_back[hand] = Vector2.ZERO
		elif swept:
			_held_back[hand] = sweep.circle(origin, raw, hand_radius, fist) - raw
		_hand_pos[hand] = raw + _held_back[hand]

	# Report anything the punching fist reaches this frame.
	if _attack_active:
		_report_hits()


## Both hands' extension, 0 (resting) .. 1 (fully punched).
func punch_amounts() -> Array:
	return _punch.duplicate()


## How far from world point `from`, along unit `dir`, the first wall or solid object lies, or `INF`
## when nothing is within `max_len`. Other characters do not count (a gun held against a person is
## not held against a wall), nor the body itself. A weapon's barrel asks this to know whether it
## touches something.
func solid_distance(from: Vector2, dir: Vector2, max_len: float) -> float:
	return sweep.solid_distance(
		from, dir, max_len, BodyHeights.muzzle(_character.posture.pose())
	)


## True while a swing is in progress (extend + retract).
func is_attacking() -> bool:
	return _attack_active


## A conservative radius from the body centre enclosing either hand's whole swept circle. The
## held item's full reach, not its shortened strike, and the support grip are included so a loadout
## change cannot leave a reachable hand outside the gate.
func near_radius() -> float:
	var item: Item = _character.inventory.current_item()
	var reach := 0.0
	var support := 0.0
	if item != null:
		reach = maxf(item.reach, 0.0)
		support = maxf(item.strike.support_gap, 0.0)
	return _character.radius + 2.0 * hand_radius + punch_gap + reach + support + REST_SLACK


## Local-space center of a hand (0 = the character's right as drawn, 1 = the left): the
## collision-resolved position.
func hand_position(hand: int) -> Vector2:
	return _hand_pos[hand]


## World-space center of a hand (the character is never rotated, so world = origin + local).
func world(hand: int) -> Vector2:
	return _character.global_position + _hand_pos[hand]


## How far a hand is thrown, 0 (resting) .. 1 (fully punched).
func punch_amount(hand: int) -> float:
	return _punch[hand]


## The hand's ideal local position, before any wall/object collision is applied: its rest pose
## in the pose's frame for that hand (its stance, which trails and swings around the aim), then the
## punch extension straight along `facing`, far enough to land `punch_gap + reach` beyond the body
## edge.
func _raw_hand_position(hand: int, item: Item, ahead: float) -> Vector2:
	var raw := _stance_hand_position(hand, ahead)
	# A long gun swung butt first is held in both hands: the other hand grips on along the barrel as
	# it turns.
	if item and item.strike.support_gap != 0.0 and hand != item.weapon_hand():
		var thrown: float = _punch[item.weapon_hand()]
		if thrown > 0.0:
			var barrel := item.strike.direction(
				Vector2.from_angle(_character.anatomy.pose.weapon_angle),
				thrown,
			)
			# Gripping at once (not eased in with the swing), or the hand would cut across the
			# weapon hand's path.
			raw = raw.lerp(
				_stance_hand_position(item.weapon_hand(), ahead) + barrel * item.strike.support_gap,
				smoothstep(0.0, 0.1, thrown),
			)
	return raw


## The hand's place from its stance and its own punch extension alone.
func _stance_hand_position(hand: int, ahead: float) -> Vector2:
	var pose = _character.anatomy.pose
	var along := Vector2.from_angle(pose.hand_angles[hand])
	var side := -1.0 if hand == 0 else 1.0
	var forward: float = pose.arms.rest_forward(hand) + ahead
	var lateral: float = pose.arms.rest_lateral(hand)
	var rest := along * forward + along.orthogonal() * (lateral * side)
	rest += pose.arms.hand_offset(hand, along)
	# Rest pose → full extension.
	var swing := maxf(_character.radius + hand_radius + punch_gap + _current_reach - forward, 0.0)
	return rest + facing * (swing * _punch[hand])


## Throw the given hand forward, then retract it. The Item decides which hand and gates it.
func punch(hand: int) -> void:
	if _punch[hand] > 0.0:
		return  # That hand is still mid-swing; skip.

	_active_hand = hand
	_attack_active = true
	_hit_bodies.clear()

	# Run on the physics step so _punch / _attack_active stay in sync with the
	# _report_hits() poll in _physics_process.
	var tween := create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var item: Item = _character.inventory.current_item()
	_tempo = item.strike.tempo if item else 1.0
	tween.tween_method(_set_punch.bind(hand), 0.0, 1.0, PUNCH_EXTEND_TIME * _tempo)   # Extend.
	tween.tween_method(_set_punch.bind(hand), 1.0, 0.0, PUNCH_RETRACT_TIME * _tempo)  # Retract.
	# Stay active across the whole swing: the fist reaches full extension a physics frame
	# after get_overlapping_bodies() would see it, so a window closing at the apex would
	# miss the hit. Per-swing dedup keeps it to one report.
	tween.tween_callback(func() -> void: _attack_active = false)


## Tween setter for a single hand's extension.
func _set_punch(value: float, hand: int) -> void:
	_punch[hand] = value


## Push and report every body the fist reaches this frame (once each per swing), ignoring self.
## Detection is a shape query at the fist's RAW (unclamped) punch position, which extends into
## whatever is being hit — the drawn hand still rests on the surface via _resolve_hand. The
## shove and damage scale with the swing's range of motion (how fast the fist is moving). A
## punch pushes (via the pushable contract) but never deforms; a wall takes nothing from it (it
## has no `apply_impulse` and no `take_damage`), the blow is only reported.
func _report_hits() -> void:
	var end := Vector2.ZERO
	var item: Item = _character.inventory.current_item()
	if item and _active_hand == item.weapon_hand():
		# The butt, once it is ahead of the hand.
		end = item.strike.end(facing, _punch[_active_hand])
		if end.dot(facing) <= 0.0:
			end = Vector2.ZERO
	var fist: Vector2 = (
		_character.global_position
		+ _raw_hand_position(_active_hand, item, _character.posture.hand_ahead())
		+ end
	)

	# Range of motion: how fast the fist is swinging this frame (1.0 = full-speed extend).
	var motion := clampf(absf(_punch_speed[_active_hand]) * PUNCH_EXTEND_TIME * _tempo, 0.0, 1.0)
	var hand := _active_hand
	# Struck at the fist (or the butt), so a piece struck off-centre turns.
	var blow := MeleeBlow.new(fist, hand_radius,
			facing * CharacterMeleeConfig.punch_impulse * motion,
			CharacterMeleeConfig.punch_damage * motion, "Punch (hand %d)" % hand)
	blow.note = ", %.0f%% swing" % (motion * 100.0)
	var posture: StringName = _character.posture.pose()
	blow.height = BodyHeights.contact(&"fist", posture)
	blow.base = BodyHeights.contact(&"ankle", posture)
	Strike.strike(_character, blow, _hit_bodies, false,
			func(body: Node, damage: float) -> void: punched.emit(hand, body, damage))
