extends RefCounted
## AI domain: the places of a district a fleeing civilian may try to hide (docs/civilians.md):
## points along its sidewalks, on the line and toward the block, and points in the rooms of every
## tower but the house. Made once for a walking ground (`civilian_controller.gd` `walk_on`) and
## kept in it, with the spots civilians have taken.

## Where the ground keeps them: `{ at: PackedVector2Array, rooms: Array }`, `rooms[i]` the room
## rect spot `i` must stay in (`Rect2()` outdoors), and the spots taken (instance id -> point).
const KEY := "hide_spots"
const TAKEN := "hide_taken"
## How far (px) in from a sidewalk's line, toward its block, the second row of spots stands, and
## in from a room's corners its spots do.
const INWARD := 28.0
## The grid of a room's spots is this far apart (px) or less.
const ROOM_STEP := 110.0
## Two civilians keep spots at least this far (px) apart.
const APART := 22.0


## The spots of `ground`, made on the first ask.
static func of(ground: Dictionary) -> Dictionary:
	if not ground.has(KEY):
		var at := PackedVector2Array()
		var rooms: Array = []
		_along_sidewalks(ground, at, rooms)
		for room: Rect2 in ground.get("rooms", []):
			_in_room(room, at, rooms)
		ground[KEY] = { "at": at, "rooms": rooms }
	return ground[KEY]


## Take `spot` for civilian `id`, letting go of any it held.
static func take(ground: Dictionary, id: int, spot: Vector2) -> void:
	var taken: Dictionary = ground.get(TAKEN, {})
	taken[id] = spot
	ground[TAKEN] = taken


## Civilian `id` holds no spot any more.
static func release(ground: Dictionary, id: int) -> void:
	(ground.get(TAKEN, {}) as Dictionary).erase(id)


## Whether another civilian than `id` holds a spot at `spot`.
static func taken_by_another(ground: Dictionary, id: int, spot: Vector2) -> bool:
	var taken: Dictionary = ground.get(TAKEN, {})
	for other: int in taken:
		if other != id and spot.distance_squared_to(taken[other]) < APART * APART:
			return true
	return false


## The spots along every sidewalk edge of `ground`'s walkway graph.
static func _along_sidewalks(ground: Dictionary, at: PackedVector2Array, rooms: Array) -> void:
	var nodes: PackedVector2Array = ground.get("nodes", PackedVector2Array())
	var buildings: Array = ground.get("buildings", [])
	var blocks: PackedInt32Array = ground.get("blocks", PackedInt32Array())
	var centres := _centres(nodes, blocks)
	for a in nodes.size():
		for b: int in ground["neighbours"][a]:
			if a > b or blocks[a] != blocks[b]:
				continue
			var inward := nodes[a].direction_to(nodes[b]).orthogonal()
			if inward.dot((centres[blocks[a]] as Vector2) - nodes[a]) < 0.0:
				inward = -inward
			for spot in _of_side(nodes[a], nodes[b], inward):
				if not buildings.any(func(body: Rect2) -> bool: return body.has_point(spot)):
					at.append(spot)
					rooms.append(Rect2())


## The spots of the side from `a` to `b`: on its line and `INWARD` toward `inward`.
static func _of_side(a: Vector2, b: Vector2, inward: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var steps := maxi(ceili(a.distance_to(b) / CivilianFlightTuning.spot_step), 1)
	for k in steps:
		var on := a.lerp(b, float(k) / steps)
		out.append(on)
		out.append(on + inward * INWARD)
	return out


## The middle of each block's nodes, by block.
static func _centres(nodes: PackedVector2Array, blocks: PackedInt32Array) -> Dictionary:
	var sums := {}
	for i in nodes.size():
		var sum: Array = sums.get(blocks[i], [Vector2.ZERO, 0])
		sums[blocks[i]] = [(sum[0] as Vector2) + nodes[i], int(sum[1]) + 1]
	var out := {}
	for block: int in sums:
		out[block] = (sums[block][0] as Vector2) / float(sums[block][1])
	return out


## The spots of `room`: a grid `ROOM_STEP` apart or less, `INWARD` in from its walls.
static func _in_room(room: Rect2, at: PackedVector2Array, rooms: Array) -> void:
	var inner := room.grow(-INWARD)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var across := ceili(inner.size.x / ROOM_STEP)
	var down := ceili(inner.size.y / ROOM_STEP)
	for x in across + 1:
		for y in down + 1:
			at.append(inner.position + inner.size * Vector2(float(x) / across, float(y) / down))
			rooms.append(room)
