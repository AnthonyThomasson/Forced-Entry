class_name CharacterPosture extends RefCounted
## How tall a body is and what it rises to in order to fire (`character.gd`'s `posture`,
## `docs/cover-and-stance.md` P1 to P6): its stance (stand or crouch), the rise of a ducked body
## over its cover (D7, D7a), the headroom check, and the drawn body easing and folding into it.
## Every change of any of them drops the cached rig here, so no caller does. The character ticks it
## each physics frame (`tick`).
##
## `stance()` is what a controller chose; `pose()` is the real height of the body (`BodyHeights`:
## standing its stature, crouched the duck, or the pose it has risen to), what its twin, a bullet's
## zone, its eye and its muzzle and a piece of cover's shelter are judged against.
##
## **The rise.** `firing_pose` is the one rule for the lowest pose a line needs; the body fires from
## the higher of it and `pose()`. The shot (`rise_for_shot`) and an NPC's choice to fire
## (`AgentVision.fire_line_clear`) both ask it. A ducked body's muzzle line is cast into the twin
## space (`TwinSpace`) from the body's centre toward the aim, however far (D7b: no reach limit);
## what it meets is the cover, the part it struck gives the cover's height (a counter's backsplash
## is taller than its top) and `BodyHeights.lowest_clearing` the lowest pose whose muzzle is over
## it; the line is cast again from that pose for a taller part behind the first, until it is clear.
## Cover no pose clears (a wardrobe, a wall), and a clearing pose with no headroom, answer
## `BodyHeights.NONE`: the body does not rise for it (a ducked one stays ducked, a risen one keeps
## its risen pose) and its round meets the cover.

## The twin layers a rise looks at: the world and vehicles, not the bodies (a body is no cover).
const MASK := PhysicsLayers.TWIN_WORLD | PhysicsLayers.TWIN_VEHICLE
## How many times the line is cast again from a higher pose: a duck, a fire-over, a standing pose.
const MAX_CASTS := 3

## The ray every ask refills.
static var _ray := PhysicsRayQueryParameters3D.new()

## The character whose body it is.
var character: Node2D
## The stance: a `CharacterPostureConfig.postures` key (`stand` or `crouch`).
var _stance: StringName = &"stand"
## Seconds until the stance may change again (`CharacterPostureConfig.change_time` after each
## change).
var _cooldown := 0.0
## What the body is drawn at, easing toward the pose: its height as a share of a standing one (1 =
## standing, down to the crouch row's).
var _drawn := 1.0
## The pose risen to (`BodyHeights.FIRE_OVER` or `STAND`), `BodyHeights.NONE` while not risen.
var _risen: StringName = BodyHeights.NONE
## Seconds until a risen body may fire (it is exposed from the moment it rises), and until it
## drops back to the duck.
var _wait := 0.0
var _dwell := 0.0


## The posture of `host`.
func _init(host: Node2D) -> void:
	character = host


## Count the cooldown and the rise's timers down (a body whose dwell is up drops back to the duck)
## and ease the drawn body toward the pose (in a vehicle the ride poses the fold instead).
func tick(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_wait = maxf(_wait - delta, 0.0)
	if _risen != BodyHeights.NONE:
		_dwell -= delta
		if _dwell <= 0.0:
			_drop_rise()
	if not character.use.is_riding():
		_ease_drawn(delta)


## Take a stance: `stand` or `crouch` (`CharacterPostureConfig.postures`). True when the character
## is in it afterwards, so asking for the stance it already holds is a harmless `true`: a
## controller can write its wanted stance every frame. Refused (false) while dead, locked in an
## interaction, within `CharacterPostureConfig.change_time` of the last change, or standing up with
## no headroom. A change drops any rise. A crouch is slower, a smaller target and cannot run.
func set_stance(wanted: StringName) -> bool:
	if wanted == _stance:
		return true
	if (character.health.is_dead
			or character.use.is_busy()
			or _cooldown > 0.0
			or not CharacterPostureConfig.postures.has(wanted)):
		return false
	if wanted == &"stand" and not has_room_for(BodyHeights.STAND):
		return false  # a taller body would grow into what is over it
	_stance = wanted
	_drop_rise()
	_cooldown = CharacterPostureConfig.change_time
	character.anatomy.invalidate_rig()
	return true


## The stance: `stand` or `crouch`.
func stance() -> StringName:
	return _stance


## The pose the body's real height is (`BodyHeights`): a standing body its stature, a crouch the
## duck, a crouch risen over its cover to fire the pose it rose to.
func pose() -> StringName:
	if _stance != &"crouch":
		return BodyHeights.STAND
	return BodyHeights.DUCK if _risen == BodyHeights.NONE else _risen


## C: crouch, or stand back up from a crouch.
func toggle() -> void:
	set_stance(&"stand" if _stance == &"crouch" else &"crouch")


## Stand, whatever the stance was (no cooldown, it is not a controller's choice): an interaction,
## a ride and death stand the body.
func stand_up() -> void:
	_stance = &"stand"
	_drop_rise()
	character.anatomy.invalidate_rig()


## Draw the body folded `amount` (0 standing .. 1 seated: the crouch fold, so `drawn_fold()` reads
## it), at once: a ride's pose, and a dying body (0) falling from the standing skeleton.
func fold(amount: float) -> void:
	_drawn = lerpf(1.0, BodyHeights.height_share(BodyHeights.DUCK), clampf(amount, 0.0, 1.0))
	character.anatomy.invalidate_rig()


## What the body is drawn at right now, easing toward the pose: its height as a share of a standing
## one (1 = standing .. the crouch row's). For the rig.
func drawn_height() -> float:
	return _drawn


## How folded the drawn body is, 0 (standing) .. 1 (crouched): the share the rig pitches the spine
## by.
func drawn_fold() -> float:
	return clampf(
		(1.0 - _drawn) / maxf(1.0 - BodyHeights.height_share(BodyHeights.DUCK), 0.01), 0.0, 1.0
	)


## How far further ahead (px) the hands are held at this posture: a crouch holds them out past its
## forward-leaning chest, and so does a stunned hunch (the chest's shift as the spine pitches
## forward by the pose's `hunch()`).
func hand_ahead() -> float:
	var spine: float = ((CharacterBodyConfig.shoulder_height - CharacterBodyConfig.hip_height)
			* character.radius)
	return (CharacterPostureConfig.body_crouch_hand_ahead * drawn_fold()
			+ spine * sin(character.anatomy.pose.gait.hunch()) * 0.5)


## Whether the body, at pose `wanted` (a `BodyHeights` pose), would stand clear of the solids over
## it: a taller cylinder in the twin space is not grown into a shelf, a lintel or a piece lying
## across it (a stand-up or a rise there is refused). True with no twin (nothing to grow into).
func has_room_for(wanted: StringName) -> bool:
	var lead := TwinSpace.walker_of(character) as CharacterTwin
	return lead == null or lead.fits(wanted)


## The lowest pose a shot along the plan `direction` for `run` px, up or down to `aim_height` (px
## above the floor, negative for a level line), needs; the body fires from the higher of that and
## `pose()` (a risen body does not drop for a lower line, `rise_for_shot`). A standing body answers
## its pose. A crouched one, risen or not, answers the lowest pose whose muzzle clears the cover in
## that line (`BodyHeights.DUCK` for none): cover is what the line meets anywhere between the body
## and the aim, near or far, and the line is cast again from each higher pose, so a part behind the
## first (a backsplash) counts. `BodyHeights.NONE` when no pose clears it, or when the one that
## would is higher than `pose()` and has no headroom (`has_room_for`).
func firing_pose(direction: Vector2, run: float, aim_height: float) -> StringName:
	if _stance != &"crouch":
		return pose()
	var needed := _clearing_pose(direction, run, aim_height)
	if (needed != BodyHeights.NONE
			and BodyHeights.muzzle(needed) > BodyHeights.muzzle(pose())
			and not has_room_for(needed)):
		return BodyHeights.NONE
	return needed


## True while a body has risen and is still taking its `CharacterRiseConfig.rise_time`: its trigger
## is held back.
func is_rising() -> bool:
	return _wait > 0.0


## Ready a shot along `direction` for `run` px to `aim_height` (`firing_pose`'s): a ducked body
## rises to the pose it fires from and holds it for `CharacterRiseConfig.dwell` (at least `cycle`,
## the gun's time between rounds, plus `dwell_margin`) after the last time this is asked. A rise
## never lowers a pose already risen to (no flicker mid-burst): a shot that pose or a lower one
## fires, or that none does, only holds the rise it has. A body is exposed as soon as it has risen
## but may fire only once `CharacterRiseConfig.rise_time` has passed: true when it may fire now
## (always for a body that is not crouched or not risen).
func rise_for_shot(direction: Vector2, run: float, aim_height: float, cycle := 0.0) -> bool:
	if _stance != &"crouch":
		return true
	var wanted := firing_pose(direction, run, aim_height)
	if wanted != BodyHeights.NONE and BodyHeights.muzzle(wanted) > BodyHeights.muzzle(pose()):
		_risen = wanted
		_wait = CharacterRiseConfig.rise_time
		character.anatomy.invalidate_rig()
	if _risen != BodyHeights.NONE:
		_dwell = maxf(CharacterRiseConfig.dwell, cycle + CharacterRiseConfig.dwell_margin)
	return _wait <= 0.0


## Duck again: no pose risen to, nothing waited for.
func _drop_rise() -> void:
	if _risen != BodyHeights.NONE:
		character.anatomy.invalidate_rig()
	_risen = BodyHeights.NONE
	_wait = 0.0
	_dwell = 0.0


## `firing_pose` of a ducked body before its headroom is asked: the lowest pose whose muzzle clears
## the cover in the line, `NONE` for cover no pose clears.
func _clearing_pose(direction: Vector2, run: float, aim_height: float) -> StringName:
	var space := TwinSpace.space_of(character)
	if space == null:
		return BodyHeights.DUCK
	var needed := BodyHeights.DUCK
	for _cast in MAX_CASTS:
		var found := _cast_from(space, direction, needed, Vector2(run, aim_height))
		if found.is_empty():
			return needed
		var next := BodyHeights.lowest_clearing(
			TwinShapes.top_of_shape(found["collider"], found["shape"])
		)
		if next == BodyHeights.NONE:
			return BodyHeights.NONE
		if BodyHeights.muzzle(next) <= BodyHeights.muzzle(needed):
			return needed  # what the line met stands under the bore: not cover
		needed = next
	return needed


## What the muzzle line of `from_pose` meets from the body's centre along the plan `direction`,
## `intersect_ray`'s dictionary ({} for a clear line). `aim` is the plan distance to the aim point
## the line runs to (x) and the height it climbs or falls to there (y; negative: it flies level).
func _cast_from(
	space: PhysicsDirectSpaceState3D,
	direction: Vector2,
	from_pose: StringName,
	aim: Vector2,
) -> Dictionary:
	var level := BodyHeights.muzzle(from_pose)
	var height: float = level if aim.y < 0.0 else aim.y
	_ray.from = PlanSpace.lift(character.global_position, level)
	_ray.to = PlanSpace.lift(
		character.global_position + direction * aim.x, maxf(height, 0.0)
	)
	_ray.collision_mask = MASK
	return space.intersect_ray(_ray)


## Ease the drawn body toward the pose (it snaps the last hair, so a settled body stops changing).
## A body drawn standing that stands, as most of a district's are every frame, has nothing to ease.
func _ease_drawn(delta: float) -> void:
	if _drawn == 1.0 and pose() == BodyHeights.STAND:
		return
	var k := 1.0 - exp(-CharacterPostureConfig.posture_ease * delta)
	var target := BodyHeights.height_share(pose())
	var next := lerpf(_drawn, target, k)
	_drawn = target if absf(next - target) < 0.002 else next
