extends RefCounted
## AI PERCEPTION sub-domain — DOORWAY GEOMETRY: going through one opening of the house into one of
## the rooms it joins (`docs/tactical-entry.md`): the door's frame (its centre `pos`, its `width`,
## the unit normal `out` away from the room and the axis `along` its wall), the room, the pie arc
## and corners, and the ground its stack stands on (`ground`, `stack_ground.gd`). Laid by
## `agent_entry.gd` `geometry`, which answers null for a way in nobody has. Read only: its arrays
## and dictionaries, and those inside them, take no write (a caller that changes a list takes a
## copy). A pie arc's points are per side; a corner is `{ pos, near, side, hard }`. Preloaded (no
## `class_name`).

const StackGround := preload("res://scenes/ai/perception/stack_ground.gd")
## `capacity` of a geometry that names none: no cap.
const NO_CAP := 99
## The fields of a record that are the way in's own; the rest are its ground's.
const FIELDS := [
	"id", "into", "pos", "width", "out", "along", "room", "depth", "capacity", "corners", "pie",
	"lookouts",
]

## What each read below hands out.
var _id := ""
var _into := ""
var _pos := Vector2.ZERO
var _width := 0.0
var _out := Vector2.ZERO
var _along := Vector2.ZERO
var _room := Rect2()
var _depth := 0.0
var _capacity := NO_CAP
var _corners: Array
var _pie: Dictionary
var _lookouts: Array
var _ground: StackGround


## The geometry the record `fields` say, keyed by the reads below and by `StackGround`'s, in copies
## of its own: a key it does not give reads as its default, one that is no read's is an error.
func _init(fields := {}) -> void:
	_id = fields.get("id", _id)
	_into = fields.get("into", _into)
	_pos = fields.get("pos", _pos)
	_width = fields.get("width", _width)
	_out = fields.get("out", _out)
	_along = fields.get("along", _along)
	_room = fields.get("room", _room)
	_depth = fields.get("depth", _depth)
	_capacity = fields.get("capacity", _capacity)
	_corners = StackGround.frozen_copy(fields.get("corners", []))
	_pie = StackGround.frozen_copy(fields.get("pie", {}))
	_lookouts = StackGround.frozen_copy(fields.get("lookouts", []))
	var rest := fields.duplicate()
	for key: String in FIELDS:
		rest.erase(key)
	_ground = StackGround.new(rest)  # Which knows the rest, or says it does not.


## The side (1 / -1 along `wall`) of the door at `door` that point `p` is on.
static func side_from(door: Vector2, wall: Vector2, p: Vector2) -> int:
	return 1 if (p - door).dot(wall) >= 0.0 else -1


## The doorway's id (`HouseRooms.opening_id`).
func id() -> String:
	return _id


## The key of the room gone into.
func into() -> String:
	return _into


## The doorway's centre.
func pos() -> Vector2:
	return _pos


## The doorway's width (px).
func width() -> float:
	return _width


## The unit normal away from the room.
func out() -> Vector2:
	return _out


## The unit axis along the wall.
func along() -> Vector2:
	return _along


## The room's rect.
func room() -> Rect2:
	return _room


## How far (px) the room runs in from the door to its far wall.
func depth() -> float:
	return _depth


## How many may go in: 2 for a short room, else `StackGround.MAX_SLOTS`.
func capacity() -> int:
	return _capacity


## The four corners of the room, `{ pos, near, side, hard }`.
func corners() -> Array:
	return _corners


## The pie arc points on each side, from the wall toward the axis.
func pie() -> Dictionary:
	return _pie


## The slots and pie points as laid out, before they are snapped onto the navmesh: where an
## entry's stack and point stand, or near it.
func lookouts() -> Array:
	return _lookouts


## Where its stack stands.
func ground() -> StackGround:
	return _ground


## The side of the door (1 / -1 along its wall) point `p` is on.
func side_of(p: Vector2) -> int:
	return side_from(_pos, _along, p)
