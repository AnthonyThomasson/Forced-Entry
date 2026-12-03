extends RefCounted
## AI PERCEPTION sub-domain — the perception's sight, its part `sight`: the sight sense
## (agent_vision.gd, `vision`, which it holds) run over every other character but the civilians
## (no part of any fight: none is ever a sighting; a line of fire still meets their bodies) — one
## character it sees, with its movement track, folded into the memory and the hostility rules — what
## is in view now (`visible_now`), whether the NPC is flash-blinded (`blind`, G15), the sight
## cadence (`SIGHT_EVERY_FRAMES`, offset by the spawn order of the NPC and of the target,
## `WorldRng`), and the reads of sight from where the NPC stands: which points it sees, where its
## sight toward a point is first blocked. Built once with its `AgentPerception`, it holds it (a
## node, so no reference cycle) for the body, the memory and its sibling parts.

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
## Physics frames between two sight tests of a character that stays inside an NPC's view cone. The
## range and cone test runs every frame, so one that enters the cone is tested at once and one that
## leaves it is dropped at once; only the line of sight and the sighting written from it are renewed
## this often, offset per NPC and target so a squad does not test on the same frame. What the NPC
## holds of a character it sees is at most this many frames old.
const SIGHT_EVERY_FRAMES := 3
## Where `_cone` holds the view distance, the near bubble and half the cone.
const CONE_VIEW := 0
const CONE_BUBBLE := 1
const CONE_HALF_FOV := 2
## The sight pass counts its cadence in the NPC's beats (`npc_pace.gd`), which the controller hands
## in at its first tick: `x` the frames in one beat, `y` the beats between two sight tests of a
## character that stays in view. `(1, SIGHT_EVERY_FRAMES)`: the pass runs every frame, as a test
## drives it.
const BEAT_EVERY_FRAME := Vector2i(1, SIGHT_EVERY_FRAMES)

## The root, physics frame and result of the character gathering shared by every perception.
static var _shared_root: Node = null
static var _shared_frame := -1
static var _shared_characters: Array = []

## The perception it belongs to.
var perception: Node
## The sight sense (FOV/range/LoS); see agent_vision.gd.
var vision: RefCounted
## Instance ids of characters visible on the latest observe() tick.
var visible_now := {}
## The same one tick earlier (what a character not due for a sight test keeps).
var _visible_before := {}
## Instance ids of characters in the view cone that have had a sight test since they entered it.
var _looked := {}
## Per-character movement track: id → { pos, vel, t, f } (last seen, game msec and game frame).
var _tracks := {}
## The NPC was flash-blinded on the latest observe() tick: it sees nothing new.
var blind := false
## The NPC is a primed ambusher (its controller's reflexes set it every tick, LD15): every
## character in its view cone gets a sight test every frame, not every `SIGHT_EVERY_FRAMES`.
var primed := false
## What the pass reads of the vision each pair's cone is tested by (`_read_cone`), at `CONE_VIEW`,
## `CONE_BUBBLE` and `CONE_HALF_FOV`: the view distance, the near bubble's radius and half the
## cone's width (radians). Doubles, not a Vector3: a Vector3 holds float32, which would round a
## `fov_degrees` or `view_distance` the vision's doubles tell apart (exact for 110 degrees only).
## Both distances are infinite with sight not gated, which puts nothing outside.
var _cone := PackedFloat64Array([INF, INF, 0.0])
## The beat the cadence counts in (`BEAT_EVERY_FRAME`: frames a beat, beats between two tests).
var beat := BEAT_EVERY_FRAME
## How many group gatherings this perception made (a fast-path test's observable).
var list_builds := 0
## How many per-NPC filtered copies of the shared list `others()` built; the sight pass reads the
## shared list itself and builds none (a fast-path test's observable).
var others_calls := 0


func _init(npc_perception: Node) -> void:
	perception = npc_perception


## Every other character (the player included, civilians apart): one sighting per character,
## superseded while it stays visible. Dead characters are skipped — corpses add no tactical
## information. A flash-blinded NPC (G15) sees nothing: no new sighting, and nothing is visible, so
## what it holds stays where it was last seen.
func see(rooms: Array) -> void:
	var own: Node = perception._character
	var self_pos: Vector2 = own.global_position
	var facing: Vector2 = own.facing
	var space: PhysicsDirectSpaceState3D = TwinSpace.space_of(own)
	var eye: float = vision.eye_height()
	var now := GameClock.msec()
	# Whole beats since the world began: the part of a beat is dropped on purpose.
	@warning_ignore("integer_division")
	var frame := WorldRng.frame_of(own) / beat.x
	var order := WorldRng.order_of(own.get_instance_id())
	_begin_pass()
	for other in (_world_characters() if not blind else []):
		# Untyped: a character freed since the list was gathered must not hit a typed assignment.
		if other == own or not is_instance_valid(other):
			continue
		if _unwatched(other):
			continue
		var point: Vector2 = other.global_position
		if _outside_view(point - self_pos, facing):
			if not _looked.is_empty():
				_looked.erase(other.get_instance_id())  # Out of the cone: its next look is at once.
			continue
		if not _due_in_view(other, frame, order):
			continue
		if not vision.sees_in_view(other, point, self_pos, space, eye):
			continue
		var sighting := _sighting_of(other, rooms, now)
		visible_now[sighting["id"]] = true
		perception._memory.remember(
			&"saw_character",
			sighting,
			maxf(perception.tuning.memory.contact_ttl, perception.tuning.memory.lead_ttl),
			str(sighting["id"]),
		)
		perception.contacts.hostility.classify(sighting, perception._memory)


## Whether sight takes no note of character `other`: a civilian.
func _unwatched(other: Node) -> bool:
	var side: Variant = other.get(&"faction")
	return side is StringName and perception.contacts.hostility.is_civilian(side)


## Start a sight pass: what was visible is what the last pass left, the flash-blind state, and the
## numbers of the vision the pass tests each pair's cone by.
func _begin_pass() -> void:
	var swap := _visible_before
	_visible_before = visible_now
	visible_now = swap
	visible_now.clear()
	blind = perception._character.stun.is_blind()
	if blind:
		_looked.clear()
	_read_cone()


## Take the vision's cone numbers for the pass (`_outside_view`): sight not gated puts nothing
## outside.
func _read_cone() -> void:
	if vision.enabled:
		_cone[CONE_VIEW] = vision.view_distance
		_cone[CONE_BUBBLE] = vision.awareness_radius
		_cone[CONE_HALF_FOV] = vision.half_fov()
	else:
		_cone[CONE_VIEW] = INF
		_cone[CONE_BUBBLE] = INF
		_cone[CONE_HALF_FOV] = 0.0


## Whether character `other` gets a sight test on its world's physics frame `frame`
## (`WorldRng.frame_of`), keeping the view-cone bookkeeping: one out of the cone is dropped (its
## next look is at once), then `_due_in_view`. The sight pass reads the same two halves inline.
func _due_for_sight(other: Node, self_pos: Vector2, facing: Vector2, frame: int) -> bool:
	if not vision.in_view(self_pos, facing, other.global_position):
		if not _looked.is_empty():
			_looked.erase(other.get_instance_id())  # Out of the cone: its next look is at once.
		return false
	var order := WorldRng.order_of(perception._character.get_instance_id())
	return _due_in_view(other, frame, order)


## Whether the offset `to` (from the NPC to a character) lies outside its view: the geometry half
## of sight, `AgentVision._in_view`'s own rule read from the vision's numbers (`_cone`), inline in
## the sight pass so a pair that is not in view costs one call
## (`kept_sight_reads_match_fresh_test.gd` pins the two together).
func _outside_view(to: Vector2, facing: Vector2) -> bool:
	var dist := to.length()
	if dist > _cone[CONE_VIEW]:
		return true
	if dist > _cone[CONE_BUBBLE]:
		return facing == Vector2.ZERO or absf(facing.angle_to(to)) > _cone[CONE_HALF_FOV]
	return false


## Whether character `other`, in view of the NPC on its world's physics frame `frame`
## (`WorldRng.frame_of`), gets a sight test, keeping the view-cone bookkeeping: a dead one is
## dropped (its next look is at once); one tested since it entered the cone is tested again every
## `SIGHT_EVERY_FRAMES` frames, offset by the NPC's and the target's spawn order, and until then
## stays what the last look saw; every frame while `primed`. One out of the cone is dropped by the
## caller.
func _due_in_view(other: Node, frame: int, order: int) -> bool:
	var id: int = other.get_instance_id()
	if "health" in other and other.health.is_dead:
		_looked.erase(id)
		return false
	if (not primed
			and _looked.has(id)
			and (frame + order + WorldRng.order_of(id)) % beat.y != 0):
		if _visible_before.has(id):
			visible_now[id] = true  # Not due: still what the last look saw.
		return false
	_looked[id] = true
	return true


## The sighting of character `other`, seen now (game msec `now`): where it is and its movement
## track, its facing, visible wounds, room, held item, reload and posture.
func _sighting_of(other: Node, rooms: Array, now: int) -> Dictionary:
	var id: int = other.get_instance_id()
	var pos: Vector2 = other.global_position
	var room := HouseRooms.at(pos, rooms)
	var item = other.inventory.current_item()
	var f = other.get("faction")
	var looking = other.get("facing")
	return {
		"id": id,
		"node": other,
		"name": str(other.name),
		"faction": f if f != null else &"",
		"ally": perception.contacts.hostility.is_ally(f if f != null else &""),
		"pos": pos,
		"vel": _track(id, pos, now),
		"facing": looking if looking is Vector2 else Vector2.ZERO,
		"wound_dmg": other.health.damage_taken(),
		"inside": not room.is_empty(),
		"room_type": room.get("type", "") if not room.is_empty() else "",
		"item": item.display_name if item != null else "nothing",
		"reloading": other.weapon.ammo.is_reloading(),
		"posture": other.posture.stance(),
	}


## Update character `id`'s movement track with a sighting at `pos` (game msec `now`) and return its
## smoothed velocity, both measured on the game clock (`GameClock`). A sighting after a long gap
## restarts the track (no velocity across the gap). `tuning.context.track_smoothing` is the share of
## a new velocity taken per game frame, so a sighting that comes several frames after the last takes
## the share they add up to.
func _track(id: int, pos: Vector2, now: int) -> Vector2:
	var frame := GameClock.frame()
	var vel := Vector2.ZERO
	var track = _tracks.get(id)
	if track != null:
		var dt: float = (now - track["t"]) / 1000.0
		if dt > 0.0 and dt < 0.5:
			var steps: int = maxi(frame - int(track["f"]), 1)
			var smoothing: float = perception.tuning.context.track_smoothing
			var share := smoothing if steps == 1 else 1.0 - pow(1.0 - smoothing, steps)
			vel = (track["vel"] as Vector2).lerp((pos - track["pos"]) / dt, share)
		elif dt == 0.0:
			vel = track["vel"]
	_tracks[id] = { "pos": pos, "vel": vel, "t": now, "f": frame }
	return vel


## Every other character in the world (the group `characters`, interface 7) under the shared world
## root, excluding the NPC itself, in tree order. A copy of `_world_characters()` for the readers
## that want their own list; the sight pass itself reads the shared one.
func others() -> Array:
	others_calls += 1
	var out: Array = []
	# Untyped: a character freed since the list was gathered must not hit a typed assignment.
	for c in _world_characters():
		if is_instance_valid(c) and c != perception._character:
			out.append(c)
	return out


## Every character under the NPC's world root, itself included, in tree order: the group
## `characters` gathered once per physics frame and world root for every perception and filtered to
## the root then. The list is shared: a reader skips what is freed since and what is its own body,
## and never edits it. Empty with no world root.
func _world_characters() -> Array:
	var root: Node = perception._character.world_root()
	if root == null:
		return []
	var frame := Engine.get_physics_frames()
	if root != _shared_root or frame != _shared_frame:
		_shared_root = root
		_shared_frame = frame
		_shared_characters = []
		for c in perception._character.get_tree().get_nodes_in_group(&"characters"):
			if root.is_ancestor_of(c):
				_shared_characters.append(c)
		list_builds += 1
	return _shared_characters


## Of world `points`, the subset the NPC can SEE right now from where it stands — view cone + clear
## line of sight over low cover, the same sight rule used to spot characters (agent_vision.gd). The
## behaviour uses it to track which parts of a room a searcher has covered. Builds the sight query
## from the NPC's body; the NPC excludes itself.
func visible_points(points: Array) -> Array:
	if points.is_empty():
		return []
	var space: PhysicsDirectSpaceState3D = TwinSpace.space_of(perception._character)
	var exclude := SightRay.exclude_of(perception._character)
	var self_pos: Vector2 = perception._character.global_position
	var facing: Vector2 = perception._character.facing
	var seen: Array = []
	for p in points:
		if vision.can_see(self_pos, facing, p, space, exclude):
			seen.append(p)
	return seen


## Where the NPC's sight from where it stands toward world point `to` is first blocked — over low
## cover, the same rule that spots characters (agent_vision.gd) — or `to` itself when the line
## reaches it. The NPC excludes itself. What the vision overlay draws its visible area from; a pure
## read.
func sight_end(to: Vector2) -> Vector2:
	var space: PhysicsDirectSpaceState3D = TwinSpace.space_of(perception._character)
	var hit: Dictionary = vision.sight_hit(
		space,
		perception._character.global_position,
		to,
		SightRay.exclude_of(perception._character),
	)
	return hit["position"] if not hit.is_empty() else to
