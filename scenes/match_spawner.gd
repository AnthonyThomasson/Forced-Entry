extends RefCounted
## The match-assembly module's helper (`MatchBuilder.populate`): where and how a match's NPCs are
## placed. Defenders go to a clear spot in a random room, the invader team in one group outside the
## house, beside its front entrance (`spawn_invader_team`); each NPC comes into the match by
## `MatchBuilder.enter` (placed, handed the house, then added under the match's `World` node) and is
## recorded in `combatants` (the spectator camera, the match HUD and the overlays observe that
## list). It places the AI's `NpcScenes` and knows the match's nav (`NavWorld.clear_of_furniture`);
## the placement rules live here so the builder only wires domains. The civilians (`MatchCivilians`)
## share its clearance (`is_clear`), the front door's strip (`front_door`, `in_strip`), the way
## in (`add`) and the rule for the parked vehicles (`displaced`, `aside_of`).
##
## **Vehicles move nobody but whom they are in the way of.** Every spot is first chosen exactly as
## if no vehicle stood anywhere; then only a character a vehicle displaces is chosen another, off a
## stream of its own and keeping off every such first spot, so no other draw shifts and nobody else
## moves, save one whose first spot someone so moved stands on now (a civilian, placed after the
## fighters and the human, whose spots theirs did not know): it is moved too.

## Minimum clearance (px) from solid furniture a character is dropped with, by default.
const CLEARANCE := 20.0
## Random points tried in a room, after its centre, before a spot there is given up.
const SPAWN_TRIES := 32
## Rings round a group's point (`spawn_invader_team`) tried for a member before it gives up: six
## hold 130 spots.
const GROUP_RINGS := 6
## How far (px) along the house's outside wall from the front entrance's centre the invader
## team's group point stands (`_beside_front_door`): well past the jamb, out of the doorway's
## straight line.
const DOOR_SIDE_OFFSET := 220.0
## How far (px) out from the house's outside wall the invader team's group point stands
## (`_beside_front_door`): across the street from the front wall, which stays in view.
const DOOR_OUT_OFFSET := 120.0
## The meta a character carries with the spot it was chosen with no vehicle parked anywhere: later
## draws are made as if it stood there.
const BARE_SPOT := &"bare_spot"
## Salt mixed into a stream's seed for the spots of whoever a vehicle displaces ("STEP").
const ASIDE_SEED_SALT := 0x53544550

## The staged match the NPCs come into.
var handle: MatchHandle = null
## Minimum clearance (px) from solid furniture a character is dropped with (twice that from another
## combatant).
var spawn_clearance: float = CLEARANCE
## How far outside the house's bounding box (px) invaders are dropped.
var invader_margin: float = 80.0
## Every NPC placed so far, in spawn order.
var combatants: Array = []


## Drop defender number `index` alone (`spawn_defenders`).
func spawn_defender(rooms: Array, rng: RandomNumberGenerator, index: int) -> void:
	spawn_defenders(rooms, rng, 1, index)


## Drop `count` defenders, numbered from `first`, each at a clear spot in a random room
## (`_room_spot`). `rng` is seeded from the spec's `seed` so a pinned layout also pins the NPCs.
## Added after the house, so they draw above it. `rooms` is WorldGen.get_rooms(house), already
## fetched by the caller.
func spawn_defenders(rooms: Array, rng: RandomNumberGenerator, count: int, first := 0) -> void:
	if rooms.is_empty():
		return
	var bare := _bare_spots()
	var rects: Array[Rect2] = []
	var spots: Array = []
	for i in count:
		rects.append(rooms[rng.randi() % rooms.size()]["rect"])
		spots.append(_room_spot(rects[i], rng, bare, false))
		bare.append(spots[i])
	var aside := aside_of(rng)
	for i in count:
		var stands: Vector2 = spots[i]
		if displaced(stands, _spots()):
			stands = _room_spot(rects[i], aside, _spots() + bare, true)
		_add_at(NpcScenes.DEFENDER, npc_name("Defender", first + i), stands, spots[i])


## Stand `character`, already in the world, at a clear spot of room `rect` drawn from `rng`, as a
## defender is.
func drop_in(character: Node2D, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var bare := _bare_spots()
	var spot := _room_spot(rect, rng, bare, false)
	var stands := spot
	if displaced(spot, _spots()):
		stands = _room_spot(rect, aside_of(rng), _spots() + bare, true)
	character.global_position = stands
	character.set_meta(BARE_SPOT, spot)


## The stream apart from `rng` that the spots of whoever a vehicle displaces are drawn from.
static func aside_of(rng: RandomNumberGenerator) -> RandomNumberGenerator:
	var aside := RandomNumberGenerator.new()
	aside.seed = rng.seed ^ ASIDE_SEED_SALT
	return aside


## Whether a parked vehicle moves whoever was chosen `spot` with none anywhere: it is no longer
## clear of them or of `taken`, where vehicles stand at all.
func displaced(spot: Vector2, taken: Array) -> bool:
	return not handle.nav.stopped_vehicles()["outlines"].is_empty() and not is_clear(spot, taken)


## `at`, or where a vehicle is in the way of it (whatever else is) the nearest spot to it that is
## clear of everything, of `rooms`' outside.
func out_of_vehicles(at: Vector2, rooms: Array) -> Vector2:
	if is_clear(at, []) or not _against_a_vehicle(at):
		return at
	var bounds := WorldGen.bounds(rooms)
	var outside := func(p: Vector2) -> bool: return _outdoors(p, rooms, bounds)
	return _group_spot(at, _spots() + _bare_spots(), outside, true)


## Whether a stopped vehicle is within `spawn_clearance` of `p`.
func _against_a_vehicle(p: Vector2) -> bool:
	return handle.nav.stopped_vehicles()["outlines"].any(
		func(outline: PackedVector2Array) -> bool:
			return Geometry2D.offset_polygon(outline, spawn_clearance).any(
				func(grown: PackedVector2Array) -> bool:
					return Geometry2D.is_point_in_polygon(p, grown),
			),
	)


## Whether `p` keeps `spawn_clearance` from every solid piece of furniture and, with `vehicles`,
## every stopped vehicle, and twice that from every point in `taken`.
func is_clear(p: Vector2, taken: Array, vehicles := true) -> bool:
	for q in taken:
		if p.distance_to(q) < spawn_clearance * 2.0:
			return false
	return handle.nav.clear_of_furniture(p, spawn_clearance, vehicles)


## Where `character` was chosen to stand with no vehicle parked anywhere (`BARE_SPOT`).
static func bare_spot(character: Node2D) -> Vector2:
	return character.get_meta(BARE_SPOT, character.global_position)


## Where the NPCs placed so far stand.
func _spots() -> Array:
	return combatants.filter(is_instance_valid).map(
		func(c: Node2D) -> Vector2: return c.global_position,
	)


## Where the NPCs placed so far were chosen to stand with no vehicle parked anywhere.
func _bare_spots() -> Array:
	return combatants.filter(is_instance_valid).map(bare_spot)


## Where a character can be dropped in room `rect`: its centre when clear, else the first clear
## point of SPAWN_TRIES drawn from `rng` (inset from the walls). Clear (`is_clear`) of `taken`, of
## the furniture (read off the shapes, so it is right on the frame the house is built) and, with
## `vehicles`, of the parked ones. The centre when nothing is clear.
func _room_spot(
	rect: Rect2,
	rng: RandomNumberGenerator,
	taken: Array,
	vehicles: bool,
) -> Vector2:
	var centre := rect.get_center()
	if is_clear(centre, taken, vehicles):
		return centre
	var inner := rect.grow(-spawn_clearance * 2.0)
	if inner.size.x > 0.0 and inner.size.y > 0.0:
		for i in SPAWN_TRIES:
			var p := inner.position + Vector2(rng.randf(), rng.randf()) * inner.size
			if is_clear(p, taken, vehicles):
				return p
	GameLog.say("No clear spawn spot in the room at %s; using its centre" % centre)
	return centre


## `add_npc`, keeping the spot `bare` it was chosen with no vehicle parked.
func _add_at(scene: PackedScene, npc_name_: String, at: Vector2, bare: Vector2) -> void:
	add_npc(scene, npc_name_, at)
	combatants.back().set_meta(BARE_SPOT, bare)


## Drop an invader team of `count` in one group outside the house, so the squad starts together:
## packed round one point away from and to the side of the front entrance `front` (its opening,
## `{}` when the house has none; `_beside_front_door`: out across the street on one side of the
## doorway, the side drawn from `rng`, so a pinned house seed pins it), or, in a house
## with no front entrance, round one point of the perimeter `invader_margin` px out of the rooms'
## bounding box, drawn from `rng`; or round `around` when given (the human invader's start with no
## vehicle parked, which a member then keeps clear of as of any combatant). Each member takes the
## spot `_group_spot` gives it, nearest the point first; beside the front entrance, none in the
## doorway's straight strip.
func spawn_invader_team(
	rooms: Array,
	rng: RandomNumberGenerator,
	count: int,
	front: Dictionary,
	around := Vector2.INF,
) -> void:
	if rooms.is_empty():
		return
	var bounds := WorldGen.bounds(rooms)
	var centre := around
	var door := {}
	if centre == Vector2.INF:
		door = front_door(front, rooms)
		if not door.is_empty():
			centre = _beside_front_door(door, rng, bounds)
	if centre == Vector2.INF:
		centre = perimeter_point(bounds.grow(invader_margin), rng.randf())
	var outside := func(p: Vector2) -> bool:
		return _outdoors(p, rooms, bounds) and not in_strip(p, door)
	var bare := _bare_spots()
	if around != Vector2.INF:
		bare.append(around)
	var spots: Array = []
	for i in count:
		spots.append(_group_spot(centre, bare, outside, false))
		bare.append(spots[i])
	for i in count:
		var stands: Vector2 = spots[i]
		if displaced(stands, _spots()):
			stands = _group_spot(centre, _spots() + bare, outside, true)
		_add_at(NpcScenes.INVADER, npc_name("Invader", i), stands, spots[i])


## The opening of the front entrance among `openings` (`WorldGen.get_openings`: `{ pos, width,
## front, exit, rooms, outward }`), or `{}` when the house has none.
static func front_opening(openings: Array) -> Dictionary:
	for o: Dictionary in openings:
		if o.get("front", false):
			return o
	return {}


## The front entrance `front` (its opening, `{ pos, width, rooms, outward, ... }`) as the team is
## placed by it: `{ pos, out, width }` (its centre, the way out of its room among `rooms`, the
## opening's `outward` for that room, and its width), or `{}` when there is none.
static func front_door(front: Dictionary, rooms: Array) -> Dictionary:
	if front.is_empty():
		return {}
	var keys: Array = front.get("rooms", [])
	for room: Dictionary in rooms:
		var i := keys.find(room["key"])
		if i >= 0:
			var out: Vector2 = front["outward"][i]
			return { "pos": front["pos"], "out": out, "width": front["width"] }
	return {}


## The invader team's group point away from and to the side of the front entrance `door`
## (`front_door`): `DOOR_SIDE_OFFSET` px along the house's outside wall from the doorway's centre
## (out of the doorway's straight line) on the side drawn from `rng`, and `DOOR_OUT_OFFSET` px out
## from the wall, facing the house's front; kept within `bounds` (the rooms' bounding box) grown by
## twice `invader_margin` less two `spawn_clearance`, so the first ring stays on the walkable ring
## round the house (`_outdoors`).
func _beside_front_door(door: Dictionary, rng: RandomNumberGenerator, bounds: Rect2) -> Vector2:
	var out: Vector2 = door["out"]
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var point: Vector2 = (
		door["pos"] + out.orthogonal() * side * DOOR_SIDE_OFFSET + out * DOOR_OUT_OFFSET
	)
	var reach := bounds.grow(invader_margin * 2.0 - spawn_clearance * 2.0)
	return point.clamp(reach.position, reach.end)


## The spot nearest `centre` for one more member of a group: `centre` itself, then the points of
## rings twice `spawn_clearance` apart round it (about one per twice `spawn_clearance` along each
## ring), the first that is `outside` (the team's rule: `_outdoors`, and, given a front entrance,
## out of its straight strip, `in_strip`) and clear of furniture and `taken` (`is_clear`, with the
## stopped vehicles or not by `vehicles`). `centre` when none is.
func _group_spot(centre: Vector2, taken: Array, outside: Callable, vehicles: bool) -> Vector2:
	var step := spawn_clearance * 2.0
	for ring in GROUP_RINGS + 1:
		var slots := maxi(1, floori(TAU * ring))
		for k in slots:
			var p := centre + Vector2.from_angle(TAU * k / slots) * step * ring
			if outside.call(p) and is_clear(p, taken, vehicles):
				return p
	GameLog.say("No clear spawn spot round %s; using it" % centre)
	return centre


## Whether `p` stands in the straight strip out of doorway `door` (`front_door`): within half its
## width of its centre along the wall. False with no `door`.
static func in_strip(p: Vector2, door: Dictionary) -> bool:
	if door.is_empty():
		return false
	var along := (door["out"] as Vector2).orthogonal()
	return absf((p - door["pos"]).dot(along)) <= float(door["width"]) / 2.0


## Whether `p` stands out of every room by `spawn_clearance` and within twice `invader_margin` of
## `bounds` (the rooms' bounding box), on the walkable ring round the house.
func _outdoors(p: Vector2, rooms: Array, bounds: Rect2) -> bool:
	for room in rooms:
		if (room["rect"] as Rect2).grow(spawn_clearance).has_point(p):
			return false
	return p.distance_to(p.clamp(bounds.position, bounds.end)) <= invader_margin * 2.0


## A point at fraction `frac` (0..1, clockwise from the top-left) around the perimeter of `rect`.
func perimeter_point(rect: Rect2, frac: float) -> Vector2:
	var d := frac * 4.0  # Four equal sides.
	if d < 1.0:
		return Vector2(lerpf(rect.position.x, rect.end.x, d), rect.position.y)          # top
	if d < 2.0:
		return Vector2(rect.end.x, lerpf(rect.position.y, rect.end.y, d - 1.0))         # right
	if d < 3.0:
		return Vector2(lerpf(rect.end.x, rect.position.x, d - 2.0), rect.end.y)         # bottom
	return Vector2(rect.position.x, lerpf(rect.end.y, rect.position.y, d - 3.0))        # left


## The node name for NPC `index` of a kind: the plain base for the first (so existing tooling that
## addresses "Defender"/"Invader" keeps working), then "<base> 2", "<base> 3", … for the rest.
func npc_name(base: String, index: int) -> String:
	return base if index == 0 else "%s %d" % [base, index + 1]


## Instance an NPC scene named `node_name`, bring it into the match at `pos` and record it as a
## combatant (for the spectator camera + match HUD). `MatchBuilder.arm` gives it its weapon
## afterwards.
func add_npc(scene: PackedScene, node_name: String, pos: Vector2) -> void:
	combatants.append(add(scene, node_name, pos))


## Instance `scene` named `node_name` and bring it into the match at `pos` (`MatchBuilder.enter`).
func add(scene: PackedScene, node_name: String, pos: Vector2) -> Node:
	var npc := scene.instantiate() as Node2D
	npc.name = node_name
	MatchBuilder.enter(handle, npc, pos)
	return npc
