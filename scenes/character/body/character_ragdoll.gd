extends RefCounted
## Character RAGDOLL (Character domain, animate layer): the body falling on death. Builds a humanoid
## on the Physics domain's Ragdoll from the rig's standing joints (character_rig.gd) — a rigid trunk
## (chest, pelvis, belly and back, shoulders, hips), the head, elbows, fists, knees and ankles —
## held by anatomical limits: swing cones at the neck, shoulders and hips, and hinges at the elbows
## and knees that only ever bend the natural way. It is launched with the body's momentum, a topple
## along the killing blow and a buckle at the knees, then left to fall. Owned and stepped by
## character.gd once dead; read by the visuals, which draw it top-down by height. Index pairs are
## per hand side (0 = right as drawn, 1 = left), matching the hands. Tuning:
## CharacterRagdollConfig, CharacterRagdollJointConfig and CharacterRagdollFallConfig.

const Rig = preload("res://scenes/character/body/character_rig.gd")
# Joint indices, shared with the rig the body starts from.
const HEAD := Rig.HEAD
const CHEST := Rig.CHEST
const PELVIS := Rig.PELVIS
const BELLY := Rig.BELLY
const SHOULDER := Rig.SHOULDER
const HIP := Rig.HIP
const ELBOW := Rig.ELBOW
const HAND := Rig.HAND
const KNEE := Rig.KNEE
const ANKLE := Rig.ANKLE
const SPINE := Rig.SPINE
## Directions in the trunk's frame: x toward the right shoulder, y up the spine, z out of the chest.
const UP := Vector3(0.0, 1.0, 0.0)
const DOWN := Vector3(0.0, -1.0, 0.0)
const FRONT := Vector3(0.0, 0.0, 1.0)
const BACK := Vector3(0.0, 0.0, -1.0)
## The bones a lying body is felt along, each a pair of joints: the neck, the trunk and the limbs.
const LIE_BONES := [
	[CHEST, HEAD], [CHEST, PELVIS], [SHOULDER[0], SHOULDER[1]], [HIP[0], HIP[1]],
	[SHOULDER[0], HIP[0]], [SHOULDER[1], HIP[1]],
	[SHOULDER[0], ELBOW[0]], [ELBOW[0], HAND[0]], [SHOULDER[1], ELBOW[1]], [ELBOW[1], HAND[1]],
	[HIP[0], KNEE[0]], [KNEE[0], ANKLE[0]], [HIP[1], KNEE[1]], [KNEE[1], ANKLE[1]],
]

## The simulated body (Physics domain).
var body := Ragdoll.new()
## The plan box (local) the body lies in, each of its `LIE_BONES`' own, and whether it has moved
## since they were worked out (`_lie_area`).
var _lie_box := Rect2()
var _bone_boxes: Array[Rect2] = []
var _lie_box_stale := true
## The trunk's frame id in `body`.
var _frame := 0
## The world's stream (`WorldRng`) the fall's topple and jolts draw from.
var _rng: RandomNumberGenerator


## Build the body standing as the rig holds `character`, moving at `momentum` (px/s) and knocked
## over along `blow` (the killing hit's direction; zero for none).
func _init(character: Node2D, momentum: Vector2, blow: Vector2) -> void:
	var r: float = character.radius
	var f2 := Vector2.from_angle(character.anatomy.pose.torso_angle)
	var fwd := Vector3(f2.x, f2.y, 0.0)
	_add_points(Rig.new(character), r)
	_add_bones()
	var twin := TwinSpace.twin_for(character) as CollisionObject3D
	if twin != null:
		body.exclude.append(twin.get_rid())
	body.height_scale = Rig.squeeze(r)
	_frame = body.add_frame(PELVIS, CHEST, SHOULDER[1], fwd)
	_add_limits()
	_rng = WorldRng.of(character)
	_launch(
		momentum,
		blow,
		fwd,
		CharacterBodyConfig.hip_height * r,
		CharacterBodyConfig.shoulder_height * r,
	)


## One point per joint of `rig`, by index, sized and weighed for a body of radius `r`.
func _add_points(rig: Rig, r: float) -> void:
	var torso_r := CharacterRagdollConfig.torso_radius * r
	var limb_r := CharacterRagdollConfig.limb_radius * r
	body.add_point(
		rig.point(HEAD),
		CharacterRagdollConfig.head_radius * r,
		CharacterRagdollConfig.head_mass,
	)
	body.add_point(rig.point(CHEST), torso_r, CharacterRagdollConfig.torso_mass)
	body.add_point(rig.point(PELVIS), torso_r, CharacterRagdollConfig.torso_mass)
	# Belly and back sit off the spine, their radii reaching just to the trunk's surface, so the
	# trunk lies flat on either side (rather than rocking on a keel) and can never fold through
	# itself.
	var skin := maxf(torso_r - CharacterRagdollConfig.belly * r, 0.05 * r)
	body.add_point(rig.point(BELLY), skin, CharacterRagdollConfig.torso_mass)
	for i in 2:
		body.add_point(rig.point(SHOULDER[i]), limb_r, CharacterRagdollConfig.torso_mass)
	for i in 2:
		body.add_point(rig.point(HIP[i]), torso_r * 0.8, CharacterRagdollConfig.torso_mass)
	for i in 2:
		body.add_point(rig.point(ELBOW[i]), limb_r, CharacterRagdollConfig.elbow_mass)
	for i in 2:
		body.add_point(rig.point(HAND[i]), limb_r, CharacterRagdollConfig.hand_mass)
	for i in 2:
		body.add_point(rig.point(KNEE[i]), limb_r, CharacterRagdollConfig.knee_mass)
	for i in 2:
		body.add_point(rig.point(ANKLE[i]), limb_r, CharacterRagdollConfig.ankle_mass)
	body.add_point(rig.point(SPINE), skin, CharacterRagdollConfig.torso_mass)


## The rigid trunk and the bones to the head, elbows, fists, knees and ankles.
func _add_bones() -> void:
	body.add_rigid([CHEST, PELVIS, BELLY, SPINE, SHOULDER[0], SHOULDER[1], HIP[0], HIP[1]])
	body.add_bone(CHEST, HEAD)
	for i in 2:
		body.add_bone(SHOULDER[i], ELBOW[i])
		body.add_bone(ELBOW[i], HAND[i])
		body.add_bone(HIP[i], KNEE[i])
		body.add_bone(KNEE[i], ANKLE[i])


## The limits in the trunk's frame: the neck's, shoulders' and hips' swing cones and the elbows' and
## knees' hinges.
func _add_limits() -> void:
	body.add_swing(_frame, CHEST, HEAD, UP, _limits(CharacterRagdollJointConfig.neck_limits, 1))
	var elbow_limits := _hinge(
		FRONT, CharacterRagdollJointConfig.elbow_bend, CharacterRagdollJointConfig.elbow_slack,
	)
	var knee_limits := _hinge(
		BACK, CharacterRagdollJointConfig.knee_bend, CharacterRagdollJointConfig.knee_slack,
	)
	for i in 2:
		body.add_swing(
			_frame,
			SHOULDER[i],
			ELBOW[i],
			DOWN,
			_limits(CharacterRagdollJointConfig.shoulder_limits, i),
		)
		body.add_hinge(_frame, SHOULDER[i], ELBOW[i], HAND[i], elbow_limits)
		body.add_swing(
			_frame,
			HIP[i],
			KNEE[i],
			DOWN,
			_limits(CharacterRagdollJointConfig.hip_limits, i),
		)
		body.add_hinge(_frame, HIP[i], KNEE[i], ANKLE[i], knee_limits)


## Seed the fall: everything carries the body's momentum; the upper body is pushed over along the
## blow (or, with none, a weaker push along the momentum or a random way), the knees buckle forward
## and every point gets a small random jolt, so no two falls are alike.
func _launch(
	momentum: Vector2,
	blow: Vector2,
	fwd: Vector3,
	hip_z: float,
	shoulder_z: float,
) -> void:
	var topple := CharacterRagdollFallConfig.hit_topple
	var dir := blow
	if dir.length() < 0.001:
		dir = momentum if momentum.length() > 1.0 else Vector2.from_angle(_rng.randf() * TAU)
		topple *= 0.4
	dir = dir.normalized()
	var base := Vector3(momentum.x, momentum.y, 0.0)
	var push := Vector3(dir.x, dir.y, 0.0) * topple
	var jitter := CharacterRagdollFallConfig.jitter
	for i in body.point_count():
		var lift := clampf((body.point(i).z - hip_z) / maxf(shoulder_z - hip_z, 1.0), 0.0, 1.2)
		var jolt := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * jitter
		body.push(i, base + push * lift + jolt)
	for i in 2:
		body.push(KNEE[i], fwd * CharacterRagdollFallConfig.knee_buckle)


## Advance the fall (see Ragdoll.step).
func step(delta: float, space: PhysicsDirectSpaceState3D, origin: Vector2) -> void:
	_lie_box_stale = _lie_box_stale or not body.asleep
	body.step(delta, space, origin)


## An explosion throws the fallen body: every point gains `velocity` (px/s) along the floor and a
## hop up, and a body that had come to rest wakes.
func blast(velocity: Vector2) -> void:
	body.wake()
	var lift := velocity.length() * CharacterRagdollFallConfig.blast_lift
	for i in body.point_count():
		body.push(i, Vector3(velocity.x, velocity.y, lift))


## True once the body has come to rest.
func is_settled() -> bool:
	return body.asleep


## How high (px above the floor) the body lies at the local plan point `at`: the top of the
## thickest of its bones over it, easing to nothing over `soft` px past a bone's side. Only what is
## down on the floor counts (`CharacterRagdollConfig.lie_full` / `lie_none`), so a falling body
## counts as it comes down and a limb held up (over a sofa, a bonnet) does not. 0 where it does not
## lie.
func lie_height(at: Vector2, soft: float) -> float:
	var best := 0.0
	if not _lie_area().grow(soft).has_point(at):
		return best
	for i in LIE_BONES.size():
		# most bones are nowhere near: their box turns the point away
		if _bone_boxes[i].grow(soft).has_point(at):
			best = maxf(best, _bone_height(LIE_BONES[i], at, soft))
	return best


## The plan box outside which the body lies nowhere: its points', grown by the widest of them.
## Worked out again (each bone's box with it) only once the body has moved, for `lie_height` to
## turn most points away by.
func _lie_area() -> Rect2:
	if not _lie_box_stale:
		return _lie_box
	_lie_box_stale = false
	var first := body.point(0)
	_lie_box = Rect2(first.x, first.y, 0.0, 0.0)
	var widest := 0.0
	for i in body.point_count():
		var at := body.point(i)
		_lie_box = _lie_box.expand(Vector2(at.x, at.y))
		widest = maxf(widest, body.radius_of(i))
	_lie_box = _lie_box.grow(widest)
	_bone_boxes.resize(LIE_BONES.size())
	for i in LIE_BONES.size():
		var a := body.point(LIE_BONES[i][0])
		var b := body.point(LIE_BONES[i][1])
		var box := Rect2(a.x, a.y, 0.0, 0.0).expand(Vector2(b.x, b.y))
		var wide := maxf(body.radius_of(LIE_BONES[i][0]), body.radius_of(LIE_BONES[i][1]))
		_bone_boxes[i] = box.grow(wide)
	return _lie_box


## `lie_height` of the one bone between the joints `bone`: its radius and height at its nearest
## point to `at`.
func _bone_height(bone: Array, at: Vector2, soft: float) -> float:
	var a := body.point(bone[0])
	var b := body.point(bone[1])
	var near := Geometry2D.get_closest_point_to_segment(at, Vector2(a.x, a.y), Vector2(b.x, b.y))
	var long := maxf(Vector2(b.x - a.x, b.y - a.y).length(), 0.01)
	var share := near.distance_to(Vector2(a.x, a.y)) / long
	var radius := lerpf(body.radius_of(bone[0]), body.radius_of(bone[1]), share)
	var off := at.distance_to(near)
	if off >= radius + soft:
		return 0.0
	var height := lerpf(a.z, b.z, share)
	var top := height * body.height_scale + radius
	return (
		top * _down((height - radius) * body.height_scale)
		* smoothstep(radius + soft, radius * 0.5, off)
	)


## How far (1 .. 0) a part whose underside is `up` px off the floor lies on it.
static func _down(up: float) -> float:
	var none := CharacterRagdollConfig.lie_none
	return clampf((none - up) / (none - CharacterRagdollConfig.lie_full), 0.0, 1.0)


## Point `i`'s position (local x/y px, z = height px).
func point(i: int) -> Vector3:
	return body.point(i)


## The trunk's live orientation: x toward the right shoulder, y up the spine, z out of the chest.
func torso() -> Basis:
	return body.frame_basis(_frame)


## Which way the face looks (unit, 3D).
func face() -> Vector3:
	return _carried(UP, FRONT, CHEST, HEAD)


## Which way side `i`'s toes point (unit, 3D).
func toes(i: int) -> Vector3:
	return _carried(DOWN, FRONT, KNEE[i], ANKLE[i])


## The trunk-frame direction `front` carried by the shortest turn taking the trunk-frame `rest`
## onto the live bone `a` → `b`.
func _carried(rest: Vector3, front: Vector3, a: int, b: int) -> Vector3:
	var basis := torso()
	var from := basis * rest
	var bone := (point(b) - point(a)).normalized()
	if from.dot(bone) < -0.999:
		return -(basis * front)
	return Quaternion(from, bone) * (basis * front)


## A swing cone's limits (degrees, in body terms) as frame-axis radians for side `i` (0 = left,
## 1 = right): a limb's outside is −x on the left and +x on the right.
static func _limits(deg: Dictionary, i: int) -> Dictionary:
	var out := deg_to_rad(deg["out"])
	var across := deg_to_rad(deg["in"])
	return {
		"front": deg_to_rad(deg["front"]), "back": deg_to_rad(deg["back"]),
		"right": out if i == 1 else across, "left": across if i == 1 else out,
	}


## A limb's hinge below a joint (the elbow, the knee) hanging `DOWN` in the frame, bending toward
## `bend`: its bend range `range_deg` (x the least, y the most, degrees) and twist `slack_deg`.
static func _hinge(bend: Vector3, range_deg: Vector2, slack_deg: float) -> HingeLimits:
	var limits := HingeLimits.new()
	limits.rest = DOWN
	limits.bend = bend
	limits.min_angle = deg_to_rad(range_deg.x)
	limits.max_angle = deg_to_rad(range_deg.y)
	limits.slack = deg_to_rad(slack_deg)
	return limits
