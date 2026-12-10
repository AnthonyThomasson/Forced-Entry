extends RefCounted
## AI domain — the one encoder (`encode`, the data of an `&"order"` event, interface 10) and the one
## decoder (`decode`) of the squad's order (`squad_order.gd`), as `StackClaim` is for entry claims:
## no other code reads a key of that event. A script of its own because gdstyle counts static
## functions among the 20 public methods a script may have. Static, preloaded (no `class_name`).

const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
## The keys the squad says; a stack's `split` and `bang` are worked out from them.
const KEYS := [
	"id", "leader", "faction", "to", "kind", "room", "opening", "pos", "into", "stack_at",
	"mode", "wait_go", "beyond", "auto", "frame",
]


## The event data of the order `fields` say (the keys of `KEYS` it gives and no other; a `stack`
## also says `split`, that it forms on both sides of its door, and `bang`, that it throws first),
## read-only, its `to` a read-only copy.
static func encode(fields: Dictionary) -> Dictionary:
	var out := {}
	for key: String in KEYS:
		if fields.has(key):
			out[key] = fields[key]
	if out.get("kind") == "stack":
		var mode := str(out.get("mode", ""))
		# A stack takes a side of its door unless it is split; a join says neither (D30).
		out["split"] = mode != StackClaim.JOIN and not out.has("stack_at")
		out["bang"] = StackClaim.throws_first(mode)
	if out.has("to"):
		var recipients: Array = (out["to"] as Array).duplicate()
		recipients.make_read_only()
		out["to"] = recipients
	out.make_read_only()
	return out


## Whether event data `data` is for `member`: its `to` names them and `ally` (`func(faction:
## StringName) -> bool`) says the side it was given on is theirs. Asked before `decode`, so only
## those an order is for build one.
static func is_for(data: Dictionary, member: Node, ally: Callable) -> bool:
	return ((data.get("to", []) as Array).has(member)
			and ally.call(StringName(data.get("faction", &""))))


## The order event data `data` says, or null when it says none ({}).
static func decode(data: Dictionary) -> SquadOrder:
	return null if data.is_empty() else SquadOrder.new(data)
