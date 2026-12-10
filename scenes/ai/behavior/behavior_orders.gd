extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's orders, its part `orders` (`docs/leadership.md`): the
## squad, whether the running leaf's order is live, the order steps it radios, the walk an order
## replaces (`await_next`), an ordered stack, and their read-outs. Built once with its `Behavior`,
## it holds it (a node, so no reference cycle) for the running leaf, the body and the perception.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The base of the primitive modules, which say what an order's primitive is.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## The entry claim's wire format (whether an entry leaf is a join).
const StackClaim := preload("res://scenes/ai/perception/stack/stack_claim.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## The NPC's squad (`ai/team/squad.gd`), null without one: where a follower keeps to.
var squad: Node = null
## Progress on the order being carried out, to radio since the last `take_steps()`: { order_id,
## step }.
var _steps: Array = []
## The last step said of an order (`{ id, step }`), so a step is said once until the next differs.
var _said := {}
## An order was just taken and its decision has not landed: a walk it replaces stops
## (`await_next`). Which answer ends the wait is the decision gate's rule (`npc_cadence.gd`).
var awaiting := false


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## The order leaf the NPC is carrying out (a walk that began at the ORDER node, `docs/leadership.md`
## LD6), as `{ path, primitive, params, paused }` (JSON-safe; `paused` while an entry detour of the
## entry guard holds it, its primitive and params then the paused order's, not the detour's), or {}
## when it carries out no order. `debug_state()`'s own `primitive` and `params` are always the
## running ones.
func order_leaf() -> Dictionary:
	var task: RunningLeaf = behavior.task
	if task.path.is_empty() or str(task.path[0]) != "order":
		return {}
	var now: Dictionary = behavior.entry_run.order()
	return {
		"path": behavior.current_act(),
		"primitive": String(now["primitive"]),
		"params": behavior.json_safe(now["params"]),
		"paused": now["paused"],
	}


## Whether `leaf` is the ordered stack the NPC is already carrying out (the same `order_id`), its
## entry running or paused behind a detour of the entry guard (`docs/leadership.md` LD9).
func same(leaf: Dictionary) -> bool:
	var id = (leaf.get("params", {}) as Dictionary).get("order_id")
	if id == null or not RunningLeaf.named(leaf.get("primitive", &"hold"), behavior).runs_entry():
		return false
	var held: RunningLeaf = behavior.entry_run.order_task()
	if (not held.module(behavior).runs_entry()
			or str(held.params.get("order_id", "")) != str(id)):
		return false
	return behavior.entry_run.paused != null or behavior.entry_run.running()


## Whether the NPC is on an ordered stack's way to its door (`docs/leadership.md` LD9): running the
## entry an order gave it, or a detour of the entry guard paused in front of one. Its walk is
## guarded whatever `tuning.entry.enabled` says (D4).
func ordered_stack() -> bool:
	var held: RunningLeaf = behavior.entry_run.order_task()
	return held.module(behavior).runs_entry() and ordered_entry(held.params)


## Whether an entry leaf's `params` are an ordered stack's, which goes in the order's way (LD9): an
## order's that is no join (a join is the member's own entry joining its leader's stack, LD24).
static func ordered_entry(params: Dictionary) -> bool:
	return params.has("order_id") and not StackClaim.is_join(params)


## An order was taken (`on`, the frame it arrives: `docs/leadership.md` LD5) or the decision made
## knowing it has landed (`set_leaf` and `fallback` clear it too): until then a walk the order
## replaces stops (`stops_walk`). The intake tells the decision gate the same frame (`order_taken`),
## so a leaf from a walk begun before the order never gets here (`accepts_leaf`).
func await_next(on: bool) -> void:
	awaiting = on


## Whether the order being decided on (`awaiting`) stops the walk of the primitive `running`, as an
## arrived move stands (LD6): any walk but a fight's (`gait.walk_is_fight`: a fight goes on, a move
## chosen under COMBAT included; the watch stage still looks and shoots). A crossing or a bang's
## throw (`committed()`) is not stopped in the doorway.
func stops_walk(running: Primitive) -> bool:
	return (awaiting
			and not behavior.committed()
			and running.walking()
			and not running.gait.walk_is_fight())


## Whether the NPC is a primed ambusher (LD15): its running leaf the `ambush` of its live order, at
## its post.
func primed() -> bool:
	var leaf: Primitive = behavior.task.module(behavior)
	return leaf.primed()


## Whether the order the running leaf carries out (its `order_id`) is still the NPC's live order
## (`AgentPerception.orders.current`).
func live() -> bool:
	var task: RunningLeaf = behavior.task
	var held: SquadOrder = host.perception.orders.current()
	return (task.params.has("order_id")
			and held != null and held.id() == str(task.params["order_id"]))


## Note step `step` of the order the running leaf carries out (its `order_id`), once until the next
## step differs, for the controller to radio (`take_steps`, `docs/leadership.md` LD7). Nothing for a
## leaf that is no order.
func say_step(step: String) -> void:
	var task: RunningLeaf = behavior.task
	if not task.params.has("order_id"):
		return
	var id = task.params["order_id"]
	if str(_said.get("id", "")) == str(id) and _said.get("step", "") == step:
		return
	_said = { "id": id, "step": step }
	_steps.append({ "order_id": id, "step": step })


## The order steps to radio since the last call (`{ order_id, step }`).
func take_steps() -> Array:
	var out := _steps
	_steps = []
	return out


## Whether the running primitive is on its way somewhere it chose, which the leash break waits for
## (LD23): a walk (`walking`) not yet there, one the leash break waits for (`gait.leash_waits`).
func walk_pending() -> bool:
	var task: RunningLeaf = behavior.task
	var leaf: Primitive = task.module(behavior)
	return not task.arrived and leaf.gait.leash_waits() and leaf.walking()
