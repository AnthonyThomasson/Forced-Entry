extends RefCounted
## AI PERCEPTION sub-domain — DOORWAY GEOMETRY's stack ground: where a stack stands at one way in
## (`docs/tactical-entry.md` E20 to E22), laid by `entry/entry_slots.gd` `lay` and read through the
## geometry that holds it (`doorway_geometry.gd` `ground`). Read only: its arrays and dictionaries,
## and those inside them, take no write (a caller that changes a list takes a copy). The rows in
## its lists stay small dictionaries (`{ point, row }`, a `views` layout's `{ point, row, side,
## lat }`). A ground never laid on a baked map (`laid` false) holds the first rows only and reads
## as the defaults below. Preloaded (no `class_name`).

## Slots worked out per side: a fuller team queues in the last one.
const MAX_SLOTS := 6
## `tail_from` of a ground with no tail worked out: past every slot.
const NO_TAIL := 999
## The fields a record may give a ground, each named for the read that hands it out.
const FIELDS := [
	"kind", "files", "row1", "slots", "side", "wall_n", "seq", "tail_from", "capped",
	"views_lays", "from", "from_room", "from_depth",
]

## What each read below hands out.
var _kind := "wall"
var _files: Dictionary
var _row1: Dictionary
var _slots: Dictionary
var _side := 0
var _wall_n := MAX_SLOTS
var _seq: Array
var _tail_from := NO_TAIL
var _capped := false
var _views_lays: Dictionary
var _from := ""
var _from_room := Rect2()
var _from_depth := INF
## Whether it was laid on a baked map: its overflow (`seq`, `tail_from`, `capped`) is worked out.
var _laid := false


## The ground the record `fields` say, keyed by the reads below, in copies of its own: a key it
## does not give reads as its default, one that is no read's is an error.
func _init(fields := {}) -> void:
	for key: String in fields:
		if not FIELDS.has(key):
			push_error("A doorway geometry has no field '%s'" % key)
	_kind = fields.get("kind", _kind)
	_files = frozen_copy(fields.get("files", {}))
	_row1 = frozen_copy(fields.get("row1", { 1: MAX_SLOTS, -1: MAX_SLOTS }))
	_slots = frozen_copy(fields.get("slots", {}))
	_side = fields.get("side", _side)
	_wall_n = fields.get("wall_n", _wall_n)
	_seq = frozen_copy(fields.get("seq", []))
	_tail_from = fields.get("tail_from", _tail_from)
	_capped = fields.get("capped", _capped)
	_views_lays = frozen_copy(fields.get("views_lays", {}))
	_from = fields.get("from", _from)
	_from_room = fields.get("from_room", _from_room)
	_from_depth = fields.get("from_depth", _from_depth)
	_laid = fields.has("seq")


## The slots of a stack of `count` going in by the `views` layouts `lays` (per first side, one
## layout per stack size) whose first side is `first` (0: side 1), each `{ point, row, side, lat
## }`; [] with none.
static func pick_layout(lays: Dictionary, count: int, first: int) -> Array:
	var per: Array = lays.get(first if first != 0 else 1, [])
	return per[clampi(count, 1, per.size()) - 1] if not per.is_empty() else []


## `wall`, `views`, `open_floor` or `dead_end` (`EntrySlots.lay`).
func kind() -> String:
	return _kind


## Each side's file (1 / -1 along the wall), the nearest the door first.
func files() -> Dictionary:
	return _files


## How many of each side's file stand against the wall.
func row1() -> Dictionary:
	return _row1


## The stack slots on each side, nearest the door first.
func slots() -> Dictionary:
	return _slots


## The side (1 / -1) with more wall to stack against, 0 when even.
func side() -> int:
	return _side


## How many slots the wall, or the fewest-seen spots, hold.
func wall_n() -> int:
	return _wall_n


## The slots past what the wall holds: open floor, then the tail.
func seq() -> Array:
	return _seq


## The first slot of the tail.
func tail_from() -> int:
	return _tail_from


## Whether no tail can stand: the members past the open floor get no slot.
func capped() -> bool:
	return _capped


## A `views` ground's layouts: first side -> one per stack size.
func views_lays() -> Dictionary:
	return _views_lays


## The key of the room the stack stands in, "" outside the house.
func from() -> String:
	return _from


## That room's rect, zero outside.
func from_room() -> Rect2:
	return _from_room


## How far (px) that room runs out from the door's wall, INF outside.
func from_depth() -> float:
	return _from_depth


## Whether it was laid on a baked map (`EntrySlots.lay`).
func laid() -> bool:
	return _laid


## `pick_layout` of this ground's `views` layouts.
func views_layout(count: int, first: int) -> Array:
	return pick_layout(_views_lays, count, first)


## A copy of `value` (an array or a dictionary) that takes no write, nor do those inside it.
static func frozen_copy(value: Variant) -> Variant:
	var own: Variant = value.duplicate(true)
	_freeze(own)
	return own


## Make `value` and every array and dictionary inside it take no write.
static func _freeze(value: Variant) -> void:
	if value is Array:
		for item: Variant in value:
			_freeze(item)
		value.make_read_only()
	elif value is Dictionary:
		for item: Variant in value.values():
			_freeze(item)
		value.make_read_only()
