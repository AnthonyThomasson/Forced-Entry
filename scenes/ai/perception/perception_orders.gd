extends RefCounted
## AI PERCEPTION sub-domain — the perception's orders, its part `orders`: the leader's order the NPC
## holds (`docs/leadership.md` LD5: memory topic `order`, permanent, one per NPC), how it ends
## (done, refused, cancelled), the one that ended for the controller to radio (LD7) and the ambush
## that ends on first contact (LD15, D18). Built once with its `AgentPerception`, it holds it (a
## node, so no reference cycle) for the body, the memory and its sibling parts.

const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
const Codec := preload("res://scenes/ai/perception/squad_order_codec.gd")

## The perception it belongs to.
var perception: Node
## The order that ended done or refused, until the controller radios it (`take_ended`).
var _ended_order := {}


func _init(npc_perception: Node) -> void:
	perception = npc_perception


## Take one `&"order"` (interface 10, `docs/leadership.md` LD5) when it is for this NPC
## (`Codec.is_for`: its `to` names it, from its own side), decoded here once: kept as the live order
## (memory topic `order`, permanent, one per NPC), replacing the one it held; a `cancel` ends the
## one it holds. An order never lapses on a timer: it ends only when it is done, cancelled or
## replaced (`end`). A `go` (LD13) replaces nothing: the held stack order the NPC holds at its
## doorway is kept released (`SquadOrder.released`, latched: the stack goes once ready, however
## long before that the go came; the mode it names is the one a held rally goes in, D38), and asks
## for no new decision. True when the NPC's order changed (the controller then decides at once).
func process(data: Dictionary) -> bool:
	var ally: Callable = perception.contacts.hostility.is_ally
	if not Codec.is_for(data, perception._character, ally):
		return false
	var order := Codec.decode(data)
	if order.kind() == "go":
		var live := current()
		if live != null and live.kind() == "stack" and live.opening() == order.opening():
			_keep(live.released(order.mode()))
		return false
	if order.kind() == "cancel":
		var held := current()
		if held == null:
			return false
		end(held.id(), "cancelled")
		return true
	_keep(order)
	return true


## The live order (`process`), or null when the NPC holds none.
func current() -> SquadOrder:
	var record: Dictionary = perception._memory.recall(&"order")
	return null if record.is_empty() or record.has("ended") else record["order"]


## The room the stack of the live order is held to enter (LD13, D38): a `stack` order held for its
## leader's go (`wait_go`; a join of the human leader's rally too) whose go has come neither on the
## order (`go`) nor off the radio (`DoorStack.held` over the claims heard at its doorway); ""
## otherwise. A member holding one fights on the stack's side of the doorway (D38).
func held_room() -> String:
	var live := current()
	if live == null or live.kind() != "stack" or not live.wait_go() or live.go():
		return ""
	var into := live.into()
	var join := live.is_join()
	# The NPC as its claims under this order describe it (a join's carry no order id, D30).
	var me := StackClaim.order_terms({
		"id": "" if join else live.id(), "join": join, "hold": true, "frame": live.frame(),
	})
	me["id"] = perception._character.get_instance_id()
	me["into"] = into
	return into if perception.entry.stack(live.opening(), into).held(me) else ""


## End the live order when it is order `id`, for `why` (`done`, `refused`, `cancelled`): its record
## kept as ended beside it, so it is no longer the NPC's. One done or refused is the leader's to
## hear (`take_ended`).
func end(id: Variant, why: String) -> void:
	var held := current()
	if held == null or held.id() != str(id):
		return
	_keep(held, why)
	if why != "cancelled":
		_ended_order = { "id": held.id(), "why": why }


## The order that ended done or refused since the last call (`{ id, why }`), or {}: the controller
## radios it (LD7).
func take_ended() -> Dictionary:
	var out := _ended_order
	_ended_order = {}
	return out


## An ambush ends on first contact (`docs/leadership.md` LD15, D18): a hostile in sight, wherever it
## stands, or shots at the NPC (`under_fire`: hit, or a round landing by it). The order is then done
## and the NPC fights on its own. Footsteps heard and callouts are no contact.
func end_ambush_on_contact() -> void:
	var held := current()
	if held == null or held.kind() != "ambush":
		return
	if (perception.under_fire()
			or perception.sight.visible_now.keys().any(func(id):
				return perception.contacts.hostility.is_hostile(id, perception._memory))):
		end(held.id(), "done")


## Remember `order` as the NPC's order record; `ended` ("" while it is live) is why it ended, kept
## beside the order, never on it.
func _keep(order: SquadOrder, ended := "") -> void:
	var record := { "order": order }
	if ended != "":
		record["ended"] = ended
	perception._memory.remember(&"order", record, 0.0, "live")
