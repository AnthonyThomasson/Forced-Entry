class_name CivilianHideSpots
extends RefCounted
## AI domain: the places of a district a fleeing civilian may try to hide (docs/civilians.md):
## points along its sidewalks, on the line and toward the block, and points in the rooms of every
## tower but the house; and the spots civilians have taken. One for all the civilians bound to one
## ground together (`civilian_controller.gd` `walk_on`), so that no two take one spot. It only
## reads the ground.

## How far (px) in from a sidewalk's line, toward its block, the second row of spots stands, and
## in from a room's corners its spots do.
const INWARD := 28.0
## The grid of a room's spots is this far apart (px) or less.
const ROOM_STEP := 110.0
## Two civilians keep spots at least this far (px) apart.
const APART := 22.0

## The spots, made on the first ask: `{ at: PackedVector2Array, rooms: Array }`, `rooms[i]` the
## room rect spot `i` must stay in (`Rect2()` outdoors).
var _made := {}
## The spots taken (instance id -> point).
var _taken := {}


## The spots of `ground`, the one its civilians walk, made on the first ask.
func of(ground: CivilianGround) -> Dictionary:
	if _made.is_empty():
		var at := PackedVector2Array()
		var rooms: Array = []
		_along_sidewalks(ground, at, rooms)
		for room: Rect2 in ground.rooms:
			_in_room(room, at, rooms)
		_made = { "at": at, "rooms": rooms }
	return _made


## Take `spot` for civilian `id`, letting go of any it held.
func take(id: int, spot: Vector2) -> void:
	_taken[id] = spot


## Civilian `id` holds no spot any more.
func release(id: int) -> void:
	_taken.erase(id)


## Whether another civilian than `id` holds a spot at `spot`.
func taken_by_another(id: int, spot: Vector2) -> bool:
	for other: int in _taken:
		if other != id and spot.distance_squared_to(_taken[other]) < APART * APART:
			return true
	return false


## The spots along every sidewalk edge of `ground`'s walkway graph.
static func _along_sidewalks(
	ground: CivilianGround,
	at: PackedVector2Array,
	rooms: Array,
) -> void:
	var nodes := ground.nodes
	var buildings := ground.buildings
	var blocks := ground.blocks
	var centres := _centres(nodes, blocks)
	for a in nodes.size():
		for b: int in ground.neighbours[a]:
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
