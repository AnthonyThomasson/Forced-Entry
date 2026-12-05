extends RefCounted
## Shared set-up of the suites that ask a primitive's module with no world (not a test): a stand-in
## behaviour holding the real running leaf and the real errand, entries, orders and gait parts over
## a stand-in body, perception, locomotion, fight and entry run (`walk_stand_ins.gd`), and the ways
## to put a leaf of one primitive at one stage of its walk.

const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
const Errand := preload("res://scenes/ai/behavior/behavior_errand.gd")
const Entries := preload("res://scenes/ai/behavior/behavior_entries.gd")
const Orders := preload("res://scenes/ai/behavior/behavior_orders.gd")
const Gait := preload("res://scenes/ai/behavior/behavior_gait.gd")
const Watch := preload("res://scenes/ai/behavior/watch.gd")
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
## The stand-in body, locomotion, perception, combat and data.
const StandIns := preload("res://tests/_ai/walk_stand_ins.gd")
## Where the stand-in NPC stands.
const HERE := StandIns.HERE
## A spot far enough from `HERE` for any run.
const FAR := Vector2(900, 100)
## The interaction an `interact` leaf is to run.
const SIT := "sit"


## A fresh stand-in behaviour, its NPC at `HERE`. The caller frees it (`auto_free`).
static func behavior() -> FakeBehavior:
	return FakeBehavior.new()


## Make `primitive`'s leaf the running one of `of`, with `params`, arrived or not; its module.
static func leaf(
	of: FakeBehavior, primitive: StringName, params := {}, arrived := false
) -> Primitive:
	var task: RunningLeaf = of.task
	task.primitive = primitive
	task.params = params
	task.point = FAR
	task.arrived = arrived
	task.resolved = false
	return task.module(of)


## A `move` on its way (`look`: a room search).
static func move(of: FakeBehavior, look := false, arrived := false) -> Primitive:
	var module := leaf(of, &"move", { "look_around": look }, arrived)
	module.begin()
	return module


## A `move` that arrived in the room it searches and is covering it by sight.
static func covering(of: FakeBehavior) -> Primitive:
	return move(of, true, true)


## An `interact` leaf at `stage`: &"walking" to its object, &"in_reach" of it, &"using" it, or with
## the object &"gone".
static func interact(of: FakeBehavior, stage: StringName) -> Primitive:
	var target := Node2D.new()
	of.add_child(target)
	target.global_position = FAR
	var module := leaf(of, &"interact", { "object": target, "id": SIT })
	module.begin()
	var character: StandIns.FakeCharacter = of.host.character
	character.use.reach = []
	of.errand.interaction = null
	if stage == &"in_reach" or stage == &"using":
		character.use.reach = [{ "object": target, "specs": [{ "id": SIT }] }]
	if stage == &"using":
		module.set("in_interaction", true)
		of.errand.interaction = module as Errand.Interact
	if stage == &"gone":
		target.free()
	return module


## A `defend` or `ambush` leaf (`post`) at `stage`: &"walking" to its post, &"holding" it, or
## &"pushed_off" it, farther than the drift it holds through.
static func post(of: FakeBehavior, primitive: StringName, stage: StringName) -> Primitive:
	var module := leaf(of, primitive, {}, stage != &"walking")
	of.task.point = FAR if stage != &"holding" else HERE
	return module


## A `follow` leaf, at its spot or walking to it.
static func follow(of: FakeBehavior, arrived: bool) -> Primitive:
	return leaf(of, &"follow", {}, arrived)


## A `throw` leaf at `stage` of the throw, from a throw spot, its other `params` merged in.
static func throw(of: FakeBehavior, stage: Throw.Stage, params := {}) -> Primitive:
	var module := leaf(of, &"throw", { "walk": true, "from": FAR }.merged(params, true))
	of.host.combat.throw.stage = stage
	return module


## An `entry` leaf whose entry is `doing`.
static func entry(of: FakeBehavior, doing: EntryState.Doing, params := {}) -> Primitive:
	var module := leaf(of, &"entry", params)
	of.entry_run.now = doing
	return module


## The behaviour's side of a module and of the walk's shared rules: a real leaf and real parts.
class FakeBehavior:
	extends Node
	var task := RunningLeaf.new()
	var host := BehaviorHost.new()
	var errand: Errand
	var entries: Entries
	var orders: Orders
	var gait: Gait
	var grenades := StandIns.Data.new()
	var entry_run := FakeEntryRun.new()
	var fight := StandIns.Data.new()
	## The running choice is a COMBAT one.
	var combat_chosen := false
	## The NPC is crossing a doorway or winding up a throw.
	var committed_now := false


	func _init() -> void:
		var character := StandIns.FakeCharacter.new()
		var loco := StandIns.FakeLoco.new()
		var perception := StandIns.FakePerception.new()
		var tuning := NpcTuning.defaults()
		for node: Node in [character, loco, perception, tuning]:
			add_child(node)
		tuning.entry.enabled = true
		host.character = character
		loco.walker = character
		host.loco = loco
		host.perception = perception
		host.tuning = tuning
		host.combat = StandIns.FakeCombat.new()
		host.watch = Watch.new()
		host.watch.setup(loco, perception, tuning)
		host.watch.bind(character)
		entry_run.task_of = self
		errand = Errand.new(self)
		entries = Entries.new(self)
		orders = Orders.new(self)
		gait = Gait.new(self)


	func in_combat() -> bool:
		return combat_chosen


	func committed() -> bool:
		return committed_now


class FakeEntryRun:
	extends RefCounted
	var now := EntryState.Doing.NONE
	## The behaviour whose running leaf is the order carried out.
	var task_of: Node


	func doing() -> EntryState.Doing:
		return now


	func order_task() -> RunningLeaf:
		return task_of.get("task")


## A squad giving its follower `spot`.
class FakeSquad:
	extends Node
	var spot := FAR


	func follow_spot(_member: Node) -> Vector2:
		return spot
