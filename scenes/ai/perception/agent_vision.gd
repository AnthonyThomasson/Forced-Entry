extends RefCounted

## AI domain: the SIGHT sense for a goal-driven NPC. Pure, stateless geometry — "can this agent see
## that point right now?" — governed by tunable parameters (field of view, range, a close-range
## 360° awareness bubble, and line of sight). It holds NO policy: it never decides, remembers or
## picks. The perception runs each visible thing through it and deposits what is seen into the
## agent's memory (agent_memory.gd), so the "remember" half lives there; this is only the "see"
## half.
##
## A point is visible when it is (a) within `view_distance`, AND (b) either within
## `awareness_radius` of the agent — a near bubble you sense regardless of which way you face — or
## inside the forward cone of half-angle `fov_degrees / 2` around the agent's facing, AND (c)
## reachable by a clear line. For SIGHT that line is a 3D eye ray (General's `SightRay`):
## from the agent's eye, at the height of its posture (a standing eye looks over a table and a
## sofa, a ducked one does not), to a few points on the target (the head, chest and hips at the
## target's posture), seen if any one is clear. Only what stands in the way at that height blocks
## it: walls, doors, furniture and vehicles; a body is never in the way. Set `enabled` to false to
## make everything visible (omniscient), for debugging.
##
## This is SIGHT-only: `blocked()` / `raycast()` below stay fully physical (every solid thing
## counts) because they serve line-of-fire, cover and where a walk may go, where a bullet is still
## stopped by a table even though an agent can see across it. They are 3D rays at the height of a
## walker's ankle (`WALK_PART`: every piece stands on the floor, so one that a foot meets is hit),
## and `wall_hit` a 3D ray at a standing eye's height that only a wall or a door stops.
##
## Every ray is cast in the twin space (interface 29) the callers hand in as `space`
## (`TwinSpace.space_of` a body, `space_in` a `World2D`); a caller that holds none (null: a world
## with no twin space, a node outside the tree) gets the neutral answer, nothing in the way. The
## `exclude` rids the callers hand in are the bodies' twin rids (`SightRay.exclude_of`): a sight ray
## never reads them (a body never blocks an eye ray), a plan line looks through the bodies they
## name. This module is the sub-domain's single owner of the solid-geometry ray query: the
## perception runs its line-of-fire and cover tests through `blocked()` / `raycast()` below rather
## than repeating it.
## The part of a standing body a plan line is cast at (`BodyHeights.contact`): its ankle, where a
## foot meets what it walks into.
const WALK_PART := &"ankle"
## How many bodies on a round's line `body_in_fire_line` looks through (the welcome ones) before it
## calls the line open.
const BODIES_ON_LINE := 4

## Whether vision is gated at all; false = the agent sees everything (omniscient fallback).
var enabled: bool = true
## Maximum distance (px) at which anything can be seen.
var view_distance: float = 2520.0
## Full angular width (degrees) of the forward view cone, centred on the agent's facing.
var fov_degrees: float = 110.0:
	set(value):
		fov_degrees = value
		_half_fov = deg_to_rad(value) * 0.5
## Radius (px) of the 360° near-awareness bubble: things this close are sensed regardless of facing.
var awareness_radius: float = 48.0
## The character this sense belongs to: whose posture sets the height of its eye. None (a sense a
## stack or a door view holds for the standing person it plans for): a standing eye.
var viewer: Object = null
## Half the view cone's width in radians, kept with `fov_degrees`.
var _half_fov := deg_to_rad(110.0) * 0.5
## The 3D ray every `fire_line_clear` refills.
var _fire_ray := PhysicsRayQueryParameters3D.new()
## The 3D ray every plan line (`raycast`, `wall_hit`) refills.
var _plan_ray := PhysicsRayQueryParameters3D.new()
## What `fire_line_clear` answered this physics frame, by shooter, posture, target and point.
var _memo := {}
var _memo_frame := -1


## Whether `point` is visible to an agent at `from_pos` facing `facing`, given a physics space state
## (a body is never an obstacle to sight, so the exclude rids the callers hand in are not read). See
## the class note for the full rule. `space` may be null (treated as an unobstructed line) for
## geometry-only tests.
func can_see(
	from_pos: Vector2,
	facing: Vector2,
	point: Vector2,
	space: PhysicsDirectSpaceState3D,
	_exclude: Array,
) -> bool:
	if not enabled:
		return true
	if not _in_view(from_pos, facing, point):
		return false
	return space == null or _sees(
		space,
		from_pos,
		point,
		BodyHeights.sight_points(BodyHeights.STAND),
		[],
	)


## Whether `point` is inside the geometry of sight (view distance and the near bubble or the forward
## cone), ignoring what stands in the way; true for everything when sight is disabled. A cheap test:
## the cast of `can_see` is the costly half.
func in_view(from_pos: Vector2, facing: Vector2, point: Vector2) -> bool:
	return not enabled or _in_view(from_pos, facing, point)


## Half the view cone's width in radians (`fov_degrees` / 2), what `_in_view` tests the angle by;
## the sight pass (`PerceptionSight.see`) tests the same cone itself, a pair at a time, from this.
func half_fov() -> float:
	return _half_fov


## The geometry half of sight: `point` is within view distance and either inside the near bubble or
## the forward cone.
func _in_view(from_pos: Vector2, facing: Vector2, point: Vector2) -> bool:
	var to := point - from_pos
	var dist := to.length()
	if dist > view_distance:
		return false
	if dist > awareness_radius:
		# Outside the near bubble: must fall within the forward cone.
		if facing == Vector2.ZERO:
			return false
		if absf(facing.angle_to(to)) > _half_fov:
			return false
	return true


## Whether `node` (a Node2D) is visible — convenience wrapper over can_see using its global
## position, and the points of its own body (a character's at its posture, a piece's middle). The
## node's own twin is left out of the rays (it is the endpoint, so it must not count as something
## blocking the line to it); the line is clear when nothing ELSE is between.
func can_see_node(
	node: Node2D,
	from_pos: Vector2,
	facing: Vector2,
	space: PhysicsDirectSpaceState3D,
	_exclude: Array,
) -> bool:
	return can_see_node_at(node, from_pos, facing, space, _eye())


## `can_see_node` with the height (px) of this agent's eye given: a caller that asks of many nodes
## in a row reads it once (`eye_height`).
func can_see_node_at(
	node: Node2D,
	from_pos: Vector2,
	facing: Vector2,
	space: PhysicsDirectSpaceState3D,
	eye: float,
) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if not enabled:
		return true
	var point := node.global_position
	if not _in_view(from_pos, facing, point):
		# Out of view whatever stands between: no need to cast.
		return false
	return sees_in_view(node, point, from_pos, space, eye)


## The cast half of `can_see_node_at`, for a caller that has already found `node` (standing at plan
## point `point`) in view (`in_view`): whether a clear line runs from the eye at `from_pos`, `eye`
## px up, to any point of its body. True with sight disabled or no space.
func sees_in_view(
	node: Node2D,
	point: Vector2,
	from_pos: Vector2,
	space: PhysicsDirectSpaceState3D,
	eye: float,
) -> bool:
	if not enabled or space == null:
		return true
	return SightRay.sees(
		space,
		PlanSpace.lift(from_pos, eye),
		point,
		SightRay.target_heights(node),
		SightRay.exclude_shared(node),
	)


## The height (px) of this agent's eye: its posture's, a standing one with no viewer.
func eye_height() -> float:
	return _eye()


## The first hit that blocks SIGHT along `from`→`to` (plan points, a standing body at `to`), or {}
## when any of its points is seen. The hit is `{ position: Vector2 (plan), height: float (px),
## collider: the 2D body }` of the line to its head. Unlike `blocked() ` (physical: any solid
## collider
## stops it), this is the eye ray of the class note. Ignores `enabled`: it answers what the line
## is, the callers decide whether sight is gated. The `exclude` rids are not read: a body is no
## obstacle to sight.
func sight_hit(
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	_exclude: Array,
) -> Dictionary:
	if space == null:
		return {}
	var origin := PlanSpace.lift(from, _eye())
	var first := {}
	for height in BodyHeights.sight_points(BodyHeights.STAND):
		var found := SightRay.hit(space, origin, PlanSpace.lift(to, height))
		if found.is_empty():
			return {}
		if first.is_empty():
			first = found
	return {
		"position": PlanSpace.plan_of(first["position"]),
		"height": PlanSpace.height_of(first["position"]),
		"collider": TwinSpace.owner_of(first["collider"]),
	}


## Whether the eye at plan point `from` sees any of `heights` over plan point `to`, leaving the
## twin rids `exclude` out of the rays.
func _sees(
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	heights: PackedFloat32Array,
	exclude: Array,
) -> bool:
	return space == null or SightRay.sees(space, PlanSpace.lift(from, _eye()), to, heights, exclude)


## The height (px) of this agent's eye: its posture's, a standing one with no viewer.
func _eye() -> float:
	if is_instance_valid(viewer):
		return SightRay.eye_of(viewer)
	return BodyHeights.eye(BodyHeights.STAND)


## Whether the straight segment `from`→`to` hits a wall or solid object on the query layer. A pure
## geometry test — it ignores `enabled`, so line-of-fire and cover stay physical even when sight is
## disabled (vision gates what the agent KNOWS; this gates what a straight line can reach).
func blocked(space: PhysicsDirectSpaceState3D, from: Vector2, to: Vector2, exclude: Array) -> bool:
	return not raycast(space, from, to, exclude).is_empty()


## Whether `shooter` can fire at `target` (a body, or null for a plain point) standing at plan point
## `to`: the 3D line of a round from its muzzle to where it aims, clear of every wall, door, piece
## and vehicle (a body is no obstacle to sight; a glass pane stops a bullet) and of any living body
## but a `welcome` one (`body_in_fire_line`). The muzzle is that of the posture it fires in: the
## higher of the one it is in and the lowest pose the line needs (`CharacterPosture.firing_pose`,
## near cover or far, so what the AI gates its trigger on and what the body does when it pulls it
## are one rule, `docs/cover-and-stance.md` P6): no line for cover no pose clears or a rise with no
## headroom. It aims where its shot would, from the eye of the pose it fires in and at `to`, where
## it last knew the target (`SightRay.aim_at`: the middle of the part of it that shows, else of its
## torso; a plain point is a standing body's torso), so a piece the round clears at a standing
## body's torso may stop it at a ducked one's head.
## Asked again for the same shooter, posture, `welcome` and points in one physics frame (the watch
## and the combat both gate on it), it answers from its memo.
func fire_line_clear(
	shooter: Node2D,
	target: Node2D,
	to: Vector2,
	welcome: Callable = Callable(),
) -> bool:
	var space := TwinSpace.space_of(shooter)
	if space == null:
		return true  # outside the tree: no world, nothing in the way
	var frame := Engine.get_physics_frames()
	if frame != _memo_frame:
		_memo.clear()
		_memo_frame = frame
	var key := [
		shooter.global_position,
		SightRay.posture_of(shooter),
		shooter.posture.stance(),
		welcome,
		target.get_instance_id() if is_instance_valid(target) else 0,
		SightRay.posture_of(target) if is_instance_valid(target) else &"",
		to,
	]
	if not _memo.has(key):
		_memo[key] = _fire_clear(space, shooter, target, to, welcome)
	return _memo[key]


## `fire_line_clear` worked out: the 3D line against the world, then against bodies.
func _fire_clear(
	space: PhysicsDirectSpaceState3D,
	shooter: Node2D,
	target: Node2D,
	to: Vector2,
	welcome: Callable,
) -> bool:
	var line := _fire_line(shooter, target, to)
	if line.is_empty():
		return false  # standing on the point, or no pose the body can take clears the cover
	_fire_ray.from = line["from"]
	_fire_ray.to = line["to"]
	_fire_ray.collision_mask = SightRay.MASK
	if not space.intersect_ray(_fire_ray).is_empty():
		return false
	return _body_on(space, line, shooter, target, welcome) == null


## The living body other than `shooter` and `target` a round on `fire_line_clear`'s line would meet
## (a body is no obstacle to sight, but a round hits it: whoever stands in the way holds the shot,
## an ally, a bystander or the human player), null when none; a crouched body under the line is
## shot over. `welcome` (a `Callable(body) -> bool`, none by default) names the bodies the round may
## hit and so do not hold it: the known hostiles.
func body_in_fire_line(
	shooter: Node2D,
	target: Node2D,
	to: Vector2,
	welcome: Callable = Callable(),
) -> Node2D:
	var space := TwinSpace.space_of(shooter)
	var line := _fire_line(shooter, target, to) if space != null else {}
	return _body_on(space, line, shooter, target, welcome) if not line.is_empty() else null


## The first living body on `line` that is not `shooter`, `target` or `welcome`, null for none.
func _body_on(
	space: PhysicsDirectSpaceState3D,
	line: Dictionary,
	shooter: Node2D,
	target: Node2D,
	welcome: Callable,
) -> Node2D:
	_fire_ray.from = line["from"]
	_fire_ray.to = line["to"]
	_fire_ray.collision_mask = PhysicsLayers.TWIN_CHARACTER
	var skip := SightRay.exclude_of(shooter) + SightRay.exclude_of(target)
	var found: Node2D = null
	for _pass in BODIES_ON_LINE:
		_fire_ray.exclude = skip
		var hit := space.intersect_ray(_fire_ray)
		if hit.is_empty():
			return _end_body_ray(null)
		var body := TwinSpace.owner_of(hit["collider"])
		if body == null:
			return _end_body_ray(null)  # A twin whose owner is gone is no body.
		found = body
		if not (welcome.is_valid() and welcome.call(body)):
			return _end_body_ray(body)
		skip = skip + [hit["rid"]]
	return _end_body_ray(found)  # Past the cap every body met was welcome: the last holds the shot.


## Clear the body ray's exclusions and answer `body`.
func _end_body_ray(body: Node2D) -> Node2D:
	_fire_ray.exclude = []
	return body


## The 3D line `shooter`'s round flies to `to`, `{ from, to }` as points of the twin space: from its
## muzzle at the posture it fires in to the height it aims at; {} when it stands on the point or,
## crouched, there is no pose it can fire over the cover from. That posture is the higher of the one
## it is in and the lowest the line needs (`CharacterPosture.firing_pose`, asked with the aim of the
## eye it is in, `CharacterWeapon.aim_height_from`); the round then flies to the aim of the eye of
## the pose it fires from, as the shot's does.
func _fire_line(shooter: Node2D, target: Node2D, to: Vector2) -> Dictionary:
	var offset: Vector2 = to - shooter.global_position
	if offset.length() < 1.0:
		return {}
	var run := offset.length()
	var pose: StringName = SightRay.posture_of(shooter)
	var height := _aim_from(shooter, pose, target, to)
	var firing: StringName = shooter.posture.firing_pose(offset / run, run, height)
	if firing == BodyHeights.NONE:
		return {}
	if BodyHeights.muzzle(firing) > BodyHeights.muzzle(pose):
		pose = firing
		height = _aim_from(shooter, pose, target, to)
	return {
		"from": PlanSpace.lift(shooter.global_position, BodyHeights.muzzle(pose)),
		"to": PlanSpace.lift(to, height),
	}


## The height (px) `shooter` aims at on `target` standing at `to`, its eye in `pose`: where it last
## knew the target (not where it is), a standing body's torso for a plain point.
func _aim_from(shooter: Node2D, pose: StringName, target: Node2D, to: Vector2) -> float:
	if is_instance_valid(target) and target.get("movement") != null:
		return SightRay.aim_at(shooter, BodyHeights.eye(pose), target, to)
	return BodyHeights.sight_points(BodyHeights.STAND)[1]


## The piece that hides a body ducked at plan point `p` from the eye of a threat at `threat` (`eye`
## px up, a standing body's when negative): the first thing the lines from that eye to the ducked
## body's head, chest and hips meet when each one is stopped, null when any one is clear. The real
## 3D lines, so a sofa hides a ducked head from a threat near it or itself low but not from a
## standing one far off, whose eye looks down over its back, nor from the side of its arm or seat.
func hiding_piece(
	space: PhysicsDirectSpaceState3D,
	p: Vector2,
	threat: Vector2,
	eye := -1.0,
	_exclude: Array = [],
) -> Object:
	if space == null:
		return null
	var origin := PlanSpace.lift(threat, eye if eye >= 0.0 else BodyHeights.eye(BodyHeights.STAND))
	var first := {}
	for height in BodyHeights.sight_points(BodyHeights.DUCK):
		var found := SightRay.hit(space, origin, PlanSpace.lift(p, height))
		if found.is_empty():
			return null
		if first.is_empty():
			first = found
	return TwinSpace.owner_of(first["collider"])


## What stops a round from a body standing at plan point `from` on its way to the one at plan point
## `to` (`target`, or a standing body's for null; `posture` overrides the body's posture, a ducked
## one for the spot an NPC will take cover at): `{ body: the 2D piece, wall, door or vehicle it
## meets }`, {} when it is clear. The 3D line runs from a standing muzzle to the middle of the
## target's torso, or, when a piece stops that, to its head (a head that shows over what hides the
## rest is what an NPC aims at, `SightRay.aim_height`); the stop is the torso line's. The line of
## fire of a spot the NPC could stand at, where no shooter is to ask `fire_line_clear` of: a
## standing muzzle is the highest it fires from, and a ducked body rises as high as it needs
## (`CharacterPosture.firing_pose`, no reach limit), so what a standing muzzle clears a rise clears
## too where there is headroom (`tests/ai/perception/rise_line_matches_rise`; a beam over the spot
## is not looked for, the trigger's gate holds the shot there). A body in the way is not looked
## for: it moves, the gate holds the shot for it.
func fire_stop_from(
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	target: Node2D = null,
	posture: StringName = BodyHeights.NONE,
) -> Dictionary:
	if space == null:
		return {}
	var body_posture := posture
	if body_posture == BodyHeights.NONE:
		body_posture = BodyHeights.STAND
		if target != null and is_instance_valid(target) and target.get("movement") != null:
			body_posture = SightRay.posture_of(target)
	var points := BodyHeights.sight_points(body_posture)
	_fire_ray.from = PlanSpace.lift(from, BodyHeights.muzzle(BodyHeights.STAND))
	_fire_ray.collision_mask = SightRay.MASK
	var stop := {}
	for height: float in [points[1], points[0]]:
		_fire_ray.to = PlanSpace.lift(to, height)
		var found := space.intersect_ray(_fire_ray)
		if found.is_empty():
			return {}
		if stop.is_empty():
			stop = { "body": TwinSpace.owner_of(found["collider"]) }
	return stop


## The first solid hit along `from`→`to` (plan points) that is not one of `exclude` (twin rids), or
## an empty dict when the line is clear: a wall, a door, a piece, a vehicle or a character, found by
## a 3D ray `height` px above the floor (a walker's ankle when none is given) in the twin space, as
## `{ position, normal (plan), collider (the 2D body), collider_id, rid (its twin's rid) }`. Callers
## that need the blocking body itself (e.g. a cover test) use this instead of `blocked()`.
func raycast(
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	exclude: Array,
	height := -1.0,
) -> Dictionary:
	if space == null:
		return {}
	_aim_plan_ray(from, to, height if height >= 0.0 else BodyHeights.contact(WALK_PART))
	_plan_ray.collision_mask = PhysicsLayers.TWIN_ALL
	var skipped: Array[RID] = []
	while true:
		_plan_ray.exclude = skipped
		var found := space.intersect_ray(_plan_ray)
		if found.is_empty():
			return {}
		if exclude.has(found["rid"]):
			skipped.append(found["rid"])
			continue
		return _plan_hit(found, TwinSpace.owner_of(found["collider"]))
	return {}  # unreachable; satisfies the parser


## The first WALL along `from`→`to` (a static body: a wall or a door; furniture, which is a rigid
## body, and characters are looked through), or {} when the line reaches `to`: a 3D ray at a
## standing eye's height, so a line through a doorway under its lintel is clear. What bounds a
## doorway's view (`AgentDoorViews.door_view`).
func wall_hit(space: PhysicsDirectSpaceState3D, from: Vector2, to: Vector2) -> Dictionary:
	if space == null:
		return {}
	_aim_plan_ray(from, to, BodyHeights.eye(BodyHeights.STAND))
	_plan_ray.collision_mask = PhysicsLayers.TWIN_WORLD
	var skipped: Array[RID] = []
	while true:
		_plan_ray.exclude = skipped
		var found := space.intersect_ray(_plan_ray)
		if found.is_empty():
			return {}
		var body := TwinSpace.owner_of(found["collider"])
		if body != null and body.is_in_group(TwinSpace.HARD):
			return _plan_hit(found, body)
		skipped.append(found["rid"])
	return {}  # unreachable; satisfies the parser


## Point the plan ray at the plan line `from`→`to`, `height` px up.
func _aim_plan_ray(from: Vector2, to: Vector2, height: float) -> void:
	_plan_ray.from = PlanSpace.lift(from, height)
	_plan_ray.to = PlanSpace.lift(to, height)


## The plan line's hit for the 3D ray's `found`, whose twin stands for the 2D `body` (null for a
## twin with no owner): `intersect_ray`'s keys, in plan space.
func _plan_hit(found: Dictionary, body: Node2D) -> Dictionary:
	var normal: Vector3 = found["normal"]
	return {
		"position": PlanSpace.plan_of(found["position"]),
		"normal": Vector2(normal.x, normal.z),
		"collider": body,
		"collider_id": body.get_instance_id() if body != null else 0,
		"rid": found["rid"],
	}
