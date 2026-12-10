extends RefCounted
## AI domain — the squad's order (`docs/leadership.md` LD5): what a leader told its `to` to do, as
## anyone reads it. Only the squad issues one (`ai/team/squad.gd`), and nobody writes one: it keeps
## its own read-only copy of the `&"order"` event's keys (interface 10), which this script and its
## one encoder and decoder (`squad_order_codec.gd`) alone read. A key an order does not carry reads
## as unset: "", false, -1, `Vector2.INF` or null. A go changes no order: its holder takes a new one
## (`released`). Preloaded (no `class_name`).

const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")

## The event's keys, read-only, its `to` too.
var _data: Dictionary
## Whether the leader's go has come for it (`released`).
var _go := false
## The mode that go named ("" for none).
var _go_mode := ""


## The order the event keys `data` say, in a copy of its own: `squad_order_codec.gd` `decode`.
func _init(data: Dictionary) -> void:
	var own := data.duplicate()
	if own.has("to"):
		var recipients: Array = (own["to"] as Array).duplicate()
		recipients.make_read_only()
		own["to"] = recipients
	own.make_read_only()
	_data = own


## What it says, for a log or a failed check.
func _to_string() -> String:
	return "SquadOrder %s%s" % [_data, " go %s" % _go_mode if _go else ""]


## Its id, one per order of a side's squad.
func id() -> String:
	return str(_data.get("id", ""))


## `defend_room` / `stack` / `ambush` / `cancel` / `go` (the squad's kinds).
func kind() -> String:
	return str(_data.get("kind", ""))


## Who gave it. Untyped: the leader may have been freed since.
func leader() -> Variant:
	return _data.get("leader")


## Who it names (read-only); a member among them may have been freed since.
func to() -> Array:
	return _data.get("to", [])


## The physics frame it was issued on (`GameClock.frame()`), -1 unknown.
func frame() -> int:
	return int(_data.get("frame", -1))


## Its target point: the room's centre, the doorway's.
func pos() -> Vector2:
	return _data.get("pos", Vector2.INF)


## The room to defend, or the one an ambush is laid from.
func room() -> String:
	return str(_data.get("room", ""))


## The room on the other side of an ambushed doorway ("" outside).
func beyond() -> String:
	return str(_data.get("beyond", ""))


## The doorway a stack, an ambush or a go is about.
func opening() -> String:
	return str(_data.get("opening", ""))


## The room a stack goes into.
func into() -> String:
	return str(_data.get("into", ""))


## The click whose side along the wall a stack forms on; `Vector2.INF` for a split stack or a join.
func stack_at() -> Vector2:
	return _data.get("stack_at", Vector2.INF)


## A stack's mode (`quiet` / `stun` / `frag` / `join`), or the one a go names.
func mode() -> String:
	return str(_data.get("mode", ""))


## Whether a go was released on the squad's own account (D12), not the leader's.
func auto() -> bool:
	return bool(_data.get("auto", false))


## Whether a stack holds for the leader's go (LD13).
func wait_go() -> bool:
	return bool(_data.get("wait_go", false))


## Whether its holder has had the leader's go (`released`).
func go() -> bool:
	return _go


## The mode that go named, the one a held rally goes in (D38); "" for none.
func go_mode() -> String:
	return _go_mode


## Whether a stack forms on both sides of its door.
func split() -> bool:
	return bool(_data.get("split", false))


## Whether a stack throws a grenade in first.
func bang() -> bool:
	return bool(_data.get("bang", false))


## Whether it is a join of the leader's own stack (LD24).
func is_join() -> bool:
	return kind() == "stack" and mode() == StackClaim.JOIN


## This order once its leader's go has come, naming `go_in` ("": the mode an earlier go named
## stands): a new order, this one unchanged.
func released(go_in := "") -> SquadOrder:
	var out := SquadOrder.new(_data)
	out._go = true
	out._go_mode = go_in if go_in != "" else _go_mode
	return out
