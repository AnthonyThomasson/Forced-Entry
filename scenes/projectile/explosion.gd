class_name Explosion
## Projectile System: the burst of a grenade, called by the thrown grenade (Items) when its fuse
## runs out. `frag` is the frag grenade's blast and fragments, `stun` the stun grenade's flash and
## bang (docs/grenades.md G7 to G12). `at` is the burst point, `world` the world root, `source` the
## thrower (null when gone) and `spec` what the burst does (`BlastSpec`). Both post `&"explosion"`
## `{ position, height, kind, attacker, radius }` (the sound, the camera shake and the AI's
## perception hear it) and call `Physics.spawn_explosion` for its look. A grenade hurts and stuns
## everyone, its thrower and its own side included (G9).
##
## **The blast** reaches every hittable body with a clear line from the burst point within
## `spec.blast.radius`, measured to its centre. The line is the real 3D line in the twin space
## (`TwinSpace`, interface 29) from the burst point (the grenade's centre, at its real altitude: one
## at rest on a desk bursts at the desk's top) to a point of the body at its real height (a
## character's head, chest and hips in its posture, `BodyHeights.sight_points`: any one clear
## reaches it; a piece's middle): a wall, a door, a vehicle or a piece of furniture stops it only
## where it really stands in the way, so a ducked character behind a couch is shielded and a
## standing one right behind it is hit over the back, while one far behind it is in the couch's
## shadow. **The fragments** are 3D rays over the upper hemisphere from the same point: they outrun
## the shove, so a piece the blast throws cannot get into a fragment's way. **The flash** works by
## sight (the same line to the eye); **the bang** by range, through walls at `wall_factor` (a wall
## only: furniture muffles nothing).
##
## What the burst does to a body it reaches is one `BlastHit` (Physics) handed to `take_blast` on
## `Hittable.of(body)` (interface 3): the body takes the strike and the shove (a character through
## its health, which also scales the flash by how it faces the burst) and says on the packet what it
## did.

const Projectile = preload("res://scenes/projectile/projectile.gd")
## The twin layers the shape query of the bodies near a burst tests (walls, furniture, the living).
const MASK := PhysicsLayers.TWIN_ALL
## Most bodies one blast considers: the nearest ones.
const MAX_BODIES := 64
## The height (px) of the column a blast's circle is: taller than anything a blast reaches.
const BLAST_COLUMN := 200.0
## A backstop on the twins a line may pass through (the ones that stop it only where it ends,
## `_walk`): no room puts this many on a line (the longest is a flash's 400 px, so the cost is one
## ray per piece on it, 64 at the most). What a line that runs out reads as is the caller's rule
## (`reaches`), not a count of pieces.
const MAX_CLEARED := 64
## A cover reach no piece of furniture is ever within: only the walls stop the line (the bang, G12).
const WALLS_ONLY := -1.0
## The height (px) of a grenade's centre over what it lies on: its radius (3) and the gap it floats
## at (0.5). A burst at `altitude` bursts at `altitude + BURST_CENTRE`.
const BURST_CENTRE := 3.5
## The most a fragment may climb (the sine of its elevation): a fragment never flies exactly up.
const MAX_ELEVATION_SINE := 0.999
## The height (px) past which a fragment is spent: nothing taller than the walls (96) is left to
## strike (no fragment strikes a roof by design: `TWIN_ROOF` is in no line layer), so a steep one
## does not fly its whole reach.
const FRAGMENT_CEILING := 100.0
## The twin layers a line asks: the world and the vehicles, the characters being what it reaches.
const LINE_MASK := SightRay.MASK

## The 3D rays every line refills: the walk from the burst, and the look back from the body.
static var _ray := PhysicsRayQueryParameters3D.new()
static var _back := PhysicsRayQueryParameters3D.new()
## The 3D ray along a fragment's whole line as it leaves the burst.
static var _line := PhysicsRayQueryParameters3D.new()


## The frag grenade goes off at `at` (plan point), `altitude` px over the floor or over what it lies
## on (`ThrownGrenade.altitude()`): its blast, then its fragments.
static func frag(
	at: Vector2,
	world: Node,
	source: Node,
	spec: BlastSpec,
	altitude := 0.0,
) -> void:
	var burst := PlanSpace.lift(at, altitude + BURST_CENTRE)
	_announce(burst, &"frag", source, spec.blast.radius)
	Physics.spawn_explosion(world, at, &"frag")
	var shoved := _blast(burst, world, source, spec.blast)
	_fragments(burst, world, source, spec.fragments, shoved)


## The stun grenade goes off at `at`, `altitude` px up: its flash and its bang.
static func stun(
	at: Vector2,
	world: Node,
	source: Node,
	spec: BlastSpec,
	altitude := 0.0,
) -> void:
	var burst := PlanSpace.lift(at, altitude + BURST_CENTRE)
	var flash := spec.flash
	var bang := spec.bang
	_announce(burst, &"stun", source, flash.radius)
	Physics.spawn_explosion(world, at, &"stun")
	var space := TwinSpace.space_of(world)
	for c: Node2D in _characters(world):
		if Hittable.is_down(c):
			continue
		var d := at.distance_to(c.global_position)
		if d >= maxf(flash.radius, bang.radius):
			continue
		var seen := not _reach(space, burst, c, flash.cover_reach).is_empty()
		var walled := _reach(space, burst, c, WALLS_ONLY).is_empty()
		var hit := _hit_on(burst, c, source)
		hit.blind = _blind_time(flash, d) if seen else 0.0
		hit.deaf = (bang.max_deaf
				* clampf(1.0 - d / maxf(bang.radius, 0.01), 0.0, 1.0)
				* (bang.wall_factor if walled else 1.0))
		if d < bang.point_blank:
			hit.damage = bang.point_blank_damage
		Hittable.of(c).call(&"take_blast", hit)


## Post the burst at the 3D point `burst` for whoever listens (the Audio domain, the camera, the
## AI).
static func _announce(burst: Vector3, kind: StringName, source: Node, radius: float) -> void:
	EventBus.post(
		&"explosion",
		{
			"position": PlanSpace.plan_of(burst), "height": PlanSpace.height_of(burst),
			"kind": kind, "attacker": source, "radius": radius,
		},
	)


# --- The frag blast and its fragments (G7, G8) ----------------------------------------------------


## Strike and shove everything the blast reaches: damage and shove full out to `kill_radius`,
## falling linearly to 0 at `radius`. `burst` is the burst point in the twin space. Returns what the
## shove set moving (`BlastHit.shoved`: furniture, a door, a vehicle; not the characters).
static func _blast(
	burst: Vector3,
	world: Node,
	source: Node,
	blast: BlastSpec.Blast,
) -> Array[Node]:
	var shoved: Array[Node] = []
	var radius := blast.radius
	var at := PlanSpace.plan_of(burst)
	var space := TwinSpace.space_of(world)
	for body: Node2D in _bodies_near(space, at, radius, _characters(world)):
		var d := at.distance_to(body.global_position)
		if d >= radius:
			continue
		var reach := _reach(space, burst, body)
		if reach.is_empty():
			continue
		var strength := clampf((radius - d) / maxf(radius - blast.kill_radius, 0.01), 0.0, 1.0)
		var hit := _hit_on(burst, body, source)
		hit.strike = _strike(reach, hit.away, blast.damage * strength)
		hit.impulse = blast.impulse * strength
		# a light body is not thrown faster than the blast's top speed
		hit.max_speed = blast.max_speed
		var taker := Hittable.of(body)
		taker.call(&"take_blast", hit)
		if hit.struck:
			_tell(body, taker, hit)
		if hit.shoved:
			shoved.append(body)
	return shoved


## The `BlastHit` of a burst at `burst` on `body`, thrown by `source`, as yet doing nothing: where
## it bursts, and the way from there to the body.
static func _hit_on(burst: Vector3, body: Node2D, source: Node) -> BlastHit:
	var hit := BlastHit.new()
	hit.from = PlanSpace.plan_of(burst)
	hit.height = PlanSpace.height_of(burst)
	var out := body.global_position - hit.from
	hit.away = out.normalized() if out.length() > 0.01 else Vector2.RIGHT
	hit.source = source
	return hit


## The blast's strike on a body its line from the burst met at `reach`, dealing `damage` along
## `away`; null when it deals none. It carries no impact of its own (`speed_factor` 0: the shove is
## the `BlastHit`'s) and no height (-1): it strikes the whole body (a character's torso armour cuts
## it).
static func _strike(reach: Dictionary, away: Vector2, damage: float) -> HitInfo:
	if damage <= 0.0:
		return null
	var info := HitInfo.new()
	info.position = reach["position"]
	info.normal = reach["normal"]
	info.direction = away
	info.damage = damage
	info.speed_factor = 0.0
	info.height = -1.0  # no height: the blast strikes the whole body
	return info


## Post the `&"hit"` (outcome `blast`) the listeners hear for the strike of `hit` that `body` took
## through `taker` (`Hittable.of(body)`).
static func _tell(body: Node2D, taker: Object, hit: BlastHit) -> void:
	var surface: Dictionary = taker.call(&"get_surface") if taker.has_method(&"get_surface") else {}
	Projectile.post_hit(body, hit.strike, hit.source, &"blast", surface)


## The grenade's `fragments`: `count` bullets from the burst point `burst` over
## the upper hemisphere, evenly round the circle (each jittered within its share of it) and each at
## its own elevation: `sin(elevation) = q^flatness`, `q` a stratified draw over [0, 1) (one
## fragment in each share of the draws, shuffled over the azimuths), so most fly near level, as a
## shell's fragments do, and a few climb steeply. Low power and fast, spent past `max_range`
## (3D px). They strike like any bullet through the real twins (a wall, a piece of furniture at
## its real height, a body in its posture), so a piece lower than their line is cleared and a ducked
## body behind one is shielded, and name the thrower, who is not spared (G9).
##
## The blast has already shoved the pieces in `shoved`, but they only move at the next physics step,
## and a fragment first flies after it: so each one looks through (`Shot.passes`) the shoved pieces
## that its line does not meet as the burst finds them. A desk the blast throws up under its own
## grenade stays out of the way of the fragments that left its top.
static func _fragments(
	burst: Vector3,
	world: Node,
	source: Node,
	fragments: BlastSpec.Fragments,
	shoved: Array[Node] = [],
) -> void:
	var count := fragments.count
	if count <= 0:
		return
	var shot := Shot.new()
	shot.shooter = source
	shot.muzzle_speed = fragments.speed
	shot.penetration = fragments.penetration
	shot.strikes_shooter = true
	shot.damage = fragments.damage
	shot.height = PlanSpace.height_of(burst)
	var rng := WorldRng.of(world)
	var turn := rng.randf() * TAU
	var strata := _shuffled(count, rng)
	for i in count:
		var heading := Vector2.from_angle(
			turn + TAU * (float(i) + rng.randf_range(-0.4, 0.4)) / float(count)
		)
		var share := (float(strata[i]) + rng.randf()) / float(count)
		var sine := minf(pow(share, fragments.flatness), MAX_ELEVATION_SINE)
		shot.rise = sine / sqrt(1.0 - sine * sine)
		shot.max_range = _reach_under_ceiling(fragments.max_range, shot.height, sine)
		shot.passes = _off_the_line(
			TwinSpace.space_of(world), burst, _end_of(burst, heading, shot), shoved
		)
		ProjectileSpawner.spawn(PlanSpace.plan_of(burst), heading, world, shot)


## Where the line of a `shot` leaving `burst` along plan `heading` ends, in the twin space.
static func _end_of(burst: Vector3, heading: Vector2, shot: Shot) -> Vector3:
	var length := shot.max_range if shot.max_range > 0.0 else Projectile.DEFAULT_RANGE
	# the px of floor under `length` px of a line that climbs `rise` per px of floor
	var flat := length / sqrt(1.0 + shot.rise * shot.rise)
	return PlanSpace.lift(
		PlanSpace.plan_of(burst) + heading * flat, shot.height + shot.rise * flat
	)


## Those of `bodies` that the straight 3D line from `from` to `to` does not meet, as the twins stand
## now (all of them where there are no twins).
static func _off_the_line(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	bodies: Array[Node],
) -> Array[Node]:
	var off := bodies.duplicate()
	if space == null:
		return off
	_line.from = from
	_line.to = to
	_line.collision_mask = MASK
	_line.hit_from_inside = true
	var skip: Array[RID] = []
	while not off.is_empty():
		_line.exclude = skip
		var found := space.intersect_ray(_line)
		if found.is_empty():
			break
		off.erase(TwinSpace.owner_of(found["collider"]))
		skip.append(found["rid"])
	return off


## How far (3D px) a fragment of `reach` (<= 0: none) climbing at elevation `sine` from `height`
## flies before it passes `FRAGMENT_CEILING`: the shorter of the two.
static func _reach_under_ceiling(reach: float, height: float, sine: float) -> float:
	if sine <= 0.0:
		return reach
	var to_ceiling := maxf(FRAGMENT_CEILING - height, 1.0) / sine
	return to_ceiling if reach <= 0.0 else minf(reach, to_ceiling)


## The numbers 0 to `count` - 1 in an order `rng` draws (Fisher-Yates).
static func _shuffled(count: int, rng: RandomNumberGenerator) -> Array:
	var out: Array = range(count)
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = out[i]
		out[i] = out[j]
		out[j] = swap
	return out


# --- The flash (G11) ------------------------------------------------------------------------------


## Seconds a body `d` px from the burst, with a clear line, is blinded by it when it faces it:
## `max_blind` scaled by distance (full inside `full`, linearly less out to `radius`). The body
## scales it by how it faces the burst.
static func _blind_time(flash: BlastSpec.Flash, d: float) -> float:
	var reach := clampf((flash.radius - d) / maxf(flash.radius - flash.full, 0.01), 0.0, 1.0)
	return flash.max_blind * reach


# --- Lines and who is near ------------------------------------------------------------------------


## Every character under `world` (the group `characters`, interface 7; dead ones included), in tree
## order.
static func _characters(world: Node) -> Array:
	var out: Array = []
	for c: Node in world.get_tree().get_nodes_in_group(&"characters"):
		if world.is_ancestor_of(c):
			out.append(c)
	return out


## The bodies a blast of `radius` at `at` may reach: what its column (a cylinder of that radius
## over the whole height) overlaps in the twin space and takes a blast (furniture, the living, a
## door, a vehicle; walls are what block it, so they are left out) and the fallen characters, who
## have left the twin layers but are still shoved. Each once.
static func _bodies_near(
	space: PhysicsDirectSpaceState3D,
	at: Vector2,
	radius: float,
	characters: Array,
) -> Array:
	var column := CylinderShape3D.new()
	column.radius = radius * RenderConfig.unit
	column.height = BLAST_COLUMN * RenderConfig.unit
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = column
	query.transform = Transform3D(Basis.IDENTITY, PlanSpace.lift(at, BLAST_COLUMN * 0.5))
	query.collision_mask = MASK
	var out: Array = []
	for found: Dictionary in TwinSpace.intersecting(space, query):
		var body := TwinSpace.owner_of(found["collider"])
		# a wall is a static body that takes no blast; a door is a driven one that does
		if body == null or body.is_in_group(TwinSpace.WALLS) \
				or out.has(body):
			continue
		if Hittable.of(body).has_method(&"take_blast"):
			out.append(body)
	for c: Node2D in characters:
		if Hittable.is_down(c) and not out.has(c):
			out.append(c)
	# The shape query lists bodies in the order the engine holds them, which follows what the
	# process allocated before: nearest first (then by place) keeps every draw of the world's
	# random stream, and every hit, on the same body whatever the process ran earlier.
	out.sort_custom(func(a: Node2D, b: Node2D) -> bool: return _nearer(a, b, at))
	if out.size() > MAX_BODIES:
		out.resize(MAX_BODIES)
	return out


## Whether `a` stands nearer the burst at `at` than `b` (a tie: the leftmost, then the topmost,
## then the one spawned first: a total order, so the sort never depends on the engine's).
static func _nearer(a: Node2D, b: Node2D, at: Vector2) -> bool:
	var da := a.global_position.distance_squared_to(at)
	var db := b.global_position.distance_squared_to(at)
	if da != db:
		return da < db
	if a.global_position.x != b.global_position.x:
		return a.global_position.x < b.global_position.x
	if a.global_position.y != b.global_position.y:
		return a.global_position.y < b.global_position.y
	return WorldRng.before(a.get_instance_id(), b.get_instance_id())


## Whether something between `burst` (the burst point, a 3D point of the twin space) and a body at
## plan point `p` shields it from a burst there (G7), by `cover`: a wall, a door, a vehicle or a
## piece of furniture that the 3D line from `burst` to every point of the body in its posture
## (`cover.posture`: the head, the chest and the hips at that posture's heights) meets on its way,
## so a piece lower than the line, or one the line rises over, shields nothing; with a finite
## `cover.cover_reach` (a stun's flash, G11) the line is the eye's alone and a piece only counts
## when `p` is within that many px of it on the burst's side. The rule the blast and the flash keep,
## which the AI's perception asks of a grenade (interface 3). A space with no twins shields
## nothing.
static func shields(
	space: PhysicsDirectSpaceState3D,
	burst: Vector3,
	p: Vector2,
	cover: CoverRule,
) -> bool:
	if space == null:
		return false
	var heights := (
		PackedFloat32Array([BodyHeights.eye(cover.posture)])
		if cover.cover_reach != INF
		else BodyHeights.sight_points(cover.posture)
	)
	for height in heights:
		var found := _walk(space, burst, PlanSpace.lift(p, height), cover.cover_reach, null)
		if reaches(found, cover.cover_reach):
			return false
	return true


## The first wall or piece of furniture on the 3D line from `burst` to the point over plan point
## `to` at the chest of a body in `posture`, as its ray hit with a plan `position` (`Vector2`), or
## {} when the line reaches it: where the AI's perception looks for the shadow behind cover
## (interface 3).
static func first_stop(
	space: PhysicsDirectSpaceState3D,
	burst: Vector3,
	to: Vector2,
	posture: StringName,
) -> Dictionary:
	if space == null:
		return {}
	var chest := BodyHeights.sight_points(posture)[1]
	var found := _walk(space, burst, PlanSpace.lift(to, chest), INF, null)
	if reaches(found, INF):
		return {}
	var out := found.duplicate()
	out["position"] = PlanSpace.plan_of(found["position"])
	return out


## Where the line from the burst point `burst` meets `body`, `{ position, normal }` (plan), or {}
## when something stops it before each point of the body: a wall, a door, a vehicle or a piece of
## furniture on the 3D line (`_walk`) to the body's points, the first clear one reaching it. A
## character's points are its head, chest and hips in its posture (`BodyHeights.sight_points`; its
## eye alone for a flash, a finite `cover_reach`), a piece's its middle, a fallen body's the floor.
## The other characters stop nothing (they are not in the lines' layers). With a finite
## `cover_reach` (the flash, G11) a piece of furniture only stops the line when `body` is within
## that many px of it on the burst's side; at `WALLS_ONLY` (the bang, G12) furniture does not stop
## it at all. A line `_walk` ran out on (`MAX_CLEARED` twins) reads by `reaches`.
static func _reach(
	space: PhysicsDirectSpaceState3D,
	burst: Vector3,
	body: Node2D,
	cover_reach := INF,
) -> Dictionary:
	var from := PlanSpace.plan_of(burst)
	var outward := (body.global_position - from).normalized()
	if space == null:
		return { "position": body.global_position, "normal": -outward }
	for height in _points(body, cover_reach):
		var found := _walk(
			space, burst, PlanSpace.lift(body.global_position, height), cover_reach, body
		)
		if reaches(found, cover_reach):
			return { "position": body.global_position, "normal": -outward }
		if found.has("exhausted"):
			continue
		if TwinSpace.owner_of(found["collider"]) == body:
			var n: Vector3 = found["normal"]
			var flat := Vector2(n.x, n.z)
			return {
				"position": PlanSpace.plan_of(found["position"]),
				"normal": flat.normalized() if flat.length() > 0.001 else -outward,
			}
	return {}


## The heights (px) a line from a burst reaches `body` at: a fallen body's the floor; with a flash's
## `cover_reach` (finite: only the characters a stun asks of have one) the eye alone, for it is
## seen; else its body points (`SightRay.target_heights`: a character's at its posture, a piece's
## middle).
static func _points(body: Node2D, cover_reach: float) -> PackedFloat32Array:
	if Hittable.is_down(body):
		return PackedFloat32Array([SightRay.GROUND_POINT])
	if cover_reach != INF and cover_reach != WALLS_ONLY:
		return PackedFloat32Array([SightRay.eye_of(body)])
	return SightRay.target_heights(body)


## Whether the line `_walk` answered `found` reaches its end, by the caller's `cover_reach`: a clear
## line ({}) does, one with a stop on it does not, and one that ran out on `MAX_CLEARED` twins
## (`exhausted`) does for a finite reach (the bang's `WALLS_ONLY`, the flash's: the pieces it
## passed stopped nothing, and a wall would have ended it) and does not for INF (a frag's blast,
## where the first piece stops the line, so a line that ran out is a stop the walk lost count of).
static func reaches(found: Dictionary, cover_reach: float) -> bool:
	return found.is_empty() or (found.has("exhausted") and cover_reach != INF)


## Walk the 3D line from `from` to `to` through the twin space and return the ray hit that ends it:
## `target`'s own twin when the line meets it, else the first wall (a static body, a door among
## them) or twin with no body, a piece of furniture or a vehicle (`_against`: with a finite
## `cover_reach` only when `to` is within that many px of the face of it nearest `to`; at
## `WALLS_ONLY` never).
## A floor's slab is looked through. {} when the line is clear, and `{ exhausted = true }` once it
## has passed `MAX_CLEARED` twins that did not stop it (what that means is `reaches`).
static func _walk(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	cover_reach: float,
	target: Object,
) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = LINE_MASK
	var skip: Array[RID] = []
	for _i in MAX_CLEARED:
		_ray.exclude = skip
		var found := space.intersect_ray(_ray)
		if found.is_empty():
			return {}
		var owner := TwinSpace.owner_of(found["collider"])
		if owner == null or owner == target or owner.is_in_group(TwinSpace.HARD):
			return found
		if (owner.is_in_group(TwinSpace.BODIES)
				and cover_reach != WALLS_ONLY
				and _against(space, from, to, found, cover_reach)):
			return found
		skip.append(found["rid"])
	return { "exhausted": true }


## Whether the line's end `to` is within `cover_reach` px (plan) of the face of the piece `found` it
## meets that lies nearest `to`: the ray back from `to` toward `from` meets that piece first
## (nothing else between) and does so that near `to` (any distance for INF). A body hunched against
## the far side of a couch has the couch's face at its own; one standing back from it has the light
## come round and over.
static func _against(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	found: Dictionary,
	cover_reach: float,
) -> bool:
	if cover_reach == INF:
		return true
	_back.from = to
	_back.to = from
	_back.collision_mask = LINE_MASK
	var near := space.intersect_ray(_back)
	return (not near.is_empty()
			and near["collider"] == found["collider"]
			and PlanSpace.plan_of(to).distance_to(PlanSpace.plan_of(near["position"]))
				<= cover_reach)
