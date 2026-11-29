class_name CharacterMovement extends RefCounted
## How a character moves (`character.gd`'s `movement`): the intent its controller writes each frame
## (`move_input`, `aim_point`, `run_input`), running and stamina, the knockback it takes from shoves
## and the slow of the furniture it walks into. Each physics frame the character pulls the
## controller's intent (`pull`) and then walks it (`walk`), or holds it still in an interaction or a
## ride (`hold`). The body's stance and height are `character.posture`'s (`character_posture.gd`).

## The one shove a walking body gives a pushable piece it slid into.
const CharacterPush = preload("res://scenes/character/character_push.gd")
## `aim_height`'s two answers that name no height: fly level at the muzzle's height, or aim at the
## torso of the body at `aim_point`.
const AIM_LEVEL := -1.0
const AIM_AUTO := -2.0
## `_pace`: neither running nor ran dry, running, ran dry.
const PACE_WALKING := 0
const PACE_RUNNING := 1
const PACE_EXHAUSTED := 2

## The character moving.
var character: Node2D
## The controller child it pulls intent from each frame (any node with a `control(character,
## delta)` method); null for none. Found by the character's `_ready`.
var controller: Node
## Intent, written each frame by the controller.
## Desired move direction (already 0–1 length).
var move_input := Vector2.ZERO
## World point to face.
var aim_point := Vector2.ZERO
## How high the aim is, px above the floor, at `aim_point`: what a shot is aimed at (`AIM_LEVEL`: it
## flies level at the muzzle's height, the player's aim at the floor; `AIM_AUTO`: the centre of the
## torso of whoever stands at `aim_point`, else level, an AI's).
var aim_height := AIM_AUTO
## Wants to run; honoured only while moving with stamina left.
var run_input := false
## Move speed (px/s). Tests and sandboxes set it through `actor(..., props)` as `"movement:speed"`.
var speed := 150.0
## Stamina as a fraction of a full bar; spent while running, regained otherwise.
var stamina := 1.0
## The plan velocity (px/s) the walk was asked for last frame, then what it left after the slide:
## the plan handle's own, no 2D engine moves it. Read by what asks how a body moves by itself.
var velocity := Vector2.ZERO
## `PACE_RUNNING` this frame; `PACE_EXHAUSTED` ran dry and walks until stamina refills to
## `CharacterPaceConfig.run_resume_fraction`.
var _pace := PACE_WALKING
## Knockback velocity from objects shoved into the character; decays each frame. Added on
## top of controller-driven movement.
var _knockback := Vector2.ZERO
## Speed multiplier from pushing objects last frame (1.0 = unencumbered).
var _push_slow := 1.0


## The movement of `host`.
func _init(host: Node2D) -> void:
	character = host


## Pull this frame's intent from the controller, so facing and movement use this frame's input.
func pull(delta: float) -> void:
	if controller:
		controller.control(character, delta)


## One frame on foot: settle the running and the stamina, move and slide at the walk (or run)
## speed plus any knockback and a stun's drift, let the knockback wear off and shove what the body
## slid into (which slows it).
func walk(delta: float) -> void:
	var stun: CharacterStun = character.stun
	_update_stamina(run_input and character.posture.stance() == &"stand" and stun.level() <= 0.0
			and move_input.length() > CharacterPaceConfig.run_min_input, delta)
	velocity = move_input * _move_speed() * _push_slow + _knockback + stun.drift()
	var lead := TwinSpace.walker_of(character)
	if lead != null:
		# the 3D body walks and the 2D body is written from it (`CharacterTwin`); a body with no
		# twin yet (added this frame) stays where it is
		velocity = lead.walk(velocity)
	else:
		velocity = Vector2.ZERO
	_knockback = _knockback.move_toward(
		Vector2.ZERO,
		CharacterPushConfig.knockback_friction * delta,
	)
	_push_slow = _ease_push_slow(_apply_pushes(lead), delta)


## A frame held still (an interaction, a ride): no movement or input, stamina refilling, and any
## pending shove dropped so moving again doesn't lurch.
func hold(delta: float) -> void:
	move_input = Vector2.ZERO
	velocity = Vector2.ZERO
	_update_stamina(false, delta)
	_knockback = Vector2.ZERO


## Take a shove of `impulse`: divided by the character's mass and folded into locomotion.
func knock(impulse: Vector2) -> void:
	_knockback += impulse / character.get_mass()


## The body's momentum (px/s): the walk plus any shove. A dying body falls with it.
func momentum() -> Vector2:
	return move_input * _move_speed() * _push_slow + _knockback


## True while moving at run speed (asked to run, moving, and not out of stamina).
func is_running() -> bool:
	return _pace == PACE_RUNNING


## Stamina left, 0..1 of a full bar.
func stamina_fraction() -> float:
	return stamina


## The speed (px/s) it would cover ground at running, standing, as it is now (slowed while stunned):
## how a controller works out whether it reaches a place in time.
func run_speed() -> float:
	return _speed_in(&"stand", true)


## The speed (px/s) it would cover ground at walking, standing, as it is now (slowed while stunned
## or weighed down by the outfit): what a controller counts on when it does not run.
func walk_speed() -> float:
	return _speed_in(&"stand", false)


## Walking speed (slower in a lower posture, slowed to `CharacterStunConfig.speed` while stunned
## and by the outfit's weight), or run speed while running (only possible standing and not stunned).
func _move_speed() -> float:
	return _speed_in(character.posture.stance(), _pace == PACE_RUNNING)


## The speed (px/s) the body covers ground at in posture `which`, running or walking, as it is now
## (stunned or not, and weighed down by what it wears).
func _speed_in(which: StringName, running: bool) -> float:
	return (speed * float(CharacterPostureConfig.postures[which]["speed"])
			* (CharacterPaceConfig.run_speed_mult if running else 1.0)
			* lerpf(1.0, CharacterStunConfig.speed, character.stun.level()) * _weight_speed())


## The kg worn above what the body carries at its tuned speed
## (`CharacterPaceConfig.outfit_free_weight`).
func _extra_weight() -> float:
	return maxf(character.wardrobe.outfit.weight() - CharacterPaceConfig.outfit_free_weight, 0.0)


## The share of its speed the outfit's weight leaves the body (1 = unencumbered).
func _weight_speed() -> float:
	return maxf(
		1.0 - _extra_weight() * CharacterPaceConfig.outfit_speed_per_kg,
		CharacterPaceConfig.outfit_speed_min,
	)


## Settle this frame's running and spend or regain stamina (a heavier outfit spends it faster).
## Running dry latches `PACE_EXHAUSTED`, which holds until stamina refills to `run_resume_fraction`.
func _update_stamina(wants_run: bool, delta: float) -> void:
	if _pace != PACE_EXHAUSTED:
		_pace = PACE_RUNNING if wants_run and stamina > 0.0 else PACE_WALKING
	if _pace == PACE_RUNNING:
		var strain := 1.0 + _extra_weight() * CharacterPaceConfig.outfit_stamina_per_kg
		stamina = maxf(stamina - delta * strain / CharacterPaceConfig.run_stamina_seconds, 0.0)
		if stamina <= 0.0:
			_pace = PACE_EXHAUSTED
	else:
		stamina = minf(stamina + delta * CharacterPaceConfig.stamina_regen_per_sec, 1.0)
		if _pace == PACE_EXHAUSTED and stamina >= CharacterPaceConfig.run_resume_fraction:
			_pace = PACE_WALKING


## Shove every pushable body the character slid into this frame; return the resulting speed
## multiplier (heavier furniture slows the character more, floored so it never fully locks).
func _apply_pushes(lead: CharacterBody3D) -> float:
	var input_strength := move_input.length()
	if input_strength <= 0.0:
		return 1.0

	var heaviest := 0.0
	for contact in _slides(lead):
		var collider: Object = contact["body"]
		if collider == null or not collider.has_method("apply_impulse"):
			continue
		# The normal points back toward the character, so "into the object" is -normal.
		var dir: Vector2 = -contact["normal"]
		var impulse := (CharacterPushConfig.impulse * input_strength
				* character.get_physics_process_delta_time())
		# At the point of contact, so a piece pushed off-centre turns; carried, never driven faster
		# than we walk.
		CharacterPush.shove(
			collider,
			dir,
			impulse,
			Vector3(
				contact["at"].x,
				contact["at"].y,
				BodyHeights.contact(&"hip", character.posture.pose()),
			),
			move_input.dot(dir) * _move_speed() * _push_slow,
		)
		heaviest = maxf(heaviest, collider.get_mass())

	if heaviest <= 0.0:
		return 1.0
	return clampf(
		1.0 - heaviest * CharacterPushConfig.slow_per_weight,
		CharacterPushConfig.slow_min,
		1.0,
	)


## What the last walk slid into: `{ body, normal, at }` per contact, the normal (plan) pointing back
## at the character and `at` the plan point. A character walked in the twin space reports what its
## 3D body slid into (the 2D body of each twin); a character with no twin slid into nothing.
func _slides(lead: CharacterBody3D) -> Array[Dictionary]:
	if lead != null:
		return (lead as CharacterTwin).contacts()
	return []


## Slow down at once on contact, but recover toward full speed gradually so losing contact for a
## frame doesn't snap the speed back.
func _ease_push_slow(target: float, delta: float) -> float:
	if target <= _push_slow:
		return target
	return minf(target, _push_slow + CharacterPushConfig.slow_release * delta)
