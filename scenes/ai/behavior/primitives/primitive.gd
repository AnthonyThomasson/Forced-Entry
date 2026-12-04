extends RefCounted
## AI BEHAVIOUR sub-domain — a PRIMITIVE's module, the base: the fixed set of questions the
## behaviour's shared rules ask the running leaf's primitive, each with the answer of a primitive
## that does nothing special. One module per primitive, `primitives/<name>.gd`, overrides what
## differs and holds that primitive's own steps and state; the running leaf holds one of its own
## (`RunningLeaf.module`). Building one does nothing but build its parts: a throwaway module is
## made to ask a question of a leaf not running (`RunningLeaf.named`). The questions here are its
## life and its walk; four parts hold the rest, each a small base of its own that a module
## overrides in an inner class: `gait` (posture and running), `gaze` (the watch stage), `guard` (the
## entry guard) and `readout` (the read-outs). A module and its parts hold their Behavior (a node,
## so no reference cycle) and read the running leaf (`behavior.task`) at each use, since an entry
## detour swaps it. A question handed a leaf's params may be asked of a leaf that is not running.

## What its modules reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## The posture and running questions.
const PrimitiveGait := preload("res://scenes/ai/behavior/primitives/parts/primitive_gait.gd")
## The gaze questions.
const PrimitiveGaze := preload("res://scenes/ai/behavior/primitives/parts/primitive_gaze.gd")
## The entry guard's questions.
const PrimitiveGuard := preload("res://scenes/ai/behavior/primitives/parts/primitive_guard.gd")
## The read-outs.
const PrimitiveReadout := preload("res://scenes/ai/behavior/primitives/parts/primitive_readout.gd")

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## Its posture and whether it runs.
var gait: PrimitiveGait
## Where it looks.
var gaze: PrimitiveGaze
## How the entry guard treats its walk.
var guard: PrimitiveGuard
## What it shows the overlays and read-outs.
var readout: PrimitiveReadout


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host
	gait = PrimitiveGait.new(npc_behavior)
	gaze = PrimitiveGaze.new(npc_behavior)
	guard = PrimitiveGuard.new(npc_behavior)
	readout = PrimitiveReadout.new(npc_behavior)


## Set up the leaf just adopted into the running leaf. False when it could not begin (the leaf has
## dropped to hold and is resolved): no order step is said for it.
func begin() -> bool:
	return true


## Carry the primitive out this tick.
func step(_delta: float) -> void:
	pass


## The leaf, paused behind a detour of the entry guard, is the running one again.
func resume() -> void:
	pass


## Whether the choice is still in progress rather than finished.
func ongoing() -> bool:
	return false


## Whether the leaf wants a new decision now; `decide_timer_elapsed` is the decide cadence's.
func wants_decision(decide_timer_elapsed: bool) -> bool:
	return decide_timer_elapsed


## Whether it is on a walk an order replaces (`docs/leadership.md` LD6): the frame an order is taken
## until the decision made knowing it lands, such a walk stops. A fight is no such walk, nor is the
## rest of an entry (one stopped there stands in the doorway's funnel).
func walking() -> bool:
	return false


## Whether it is on its way somewhere it chose, which a leash break reads (`orders.walk_pending`).
func walk_pending() -> bool:
	return false


## A body seals the only way of its walk and stays (`Locomotion`'s `crowd.take_blocked`): re-plan,
## so the NPC is never held for ever. Nothing for a primitive with no walk.
func way_blocked() -> void:
	pass


## Whether the NPC is committed: no decision starts and none is adopted until it is through.
func committed() -> bool:
	return false


## Whether the leaf is pointless without a target: with no hostile left to take, it drops to hold.
func needs_target() -> bool:
	return false


## Whether it must run every frame, whatever the NPC's beat (`npc_pace.gd`, `beat.md`).
func every_frame() -> bool:
	return false


## Where it stands ("en route", "in position, ducking behind cover", …).
func progress() -> String:
	return "waiting" if not behavior.task.labels.is_empty() else ""


## Whether it is the tactical entry through a doorway, whose lifecycle is `EntryRun`'s.
func runs_entry() -> bool:
	return false


## Whether it is a primed ambush (LD15): at its post, its order live.
func primed() -> bool:
	return false


## The hostile (a contact id) a leaf with `params` was offered on and keeps its aim at after the
## contact ages out; 0 for none.
func offered_target(_params: Dictionary) -> int:
	return 0


## Give the leaf up when the target it was offered on is gone for good, neither a contact nor lost;
## true when it did (the controller re-decides).
func give_up_lost_target() -> bool:
	return false


## Note a grenade it has just thrown, for the radio; called every tick before the evade reflex is
## handed its plan.
func poll_throw() -> void:
	pass


## Whether it holds off the evade the perception's `plan` would begin.
func defers_evade(_plan: Dictionary) -> bool:
	return false


## The contact (an id) its walk goes straight at rather than round; 0 for none.
func ignored_body() -> int:
	return 0


## Stand still, an empty gun reloaded meanwhile (so a steady NPC, no decision to be had, isn't left
## unarmed): a hold, a defender at its post, a fight with nobody to fight.
func _stand() -> void:
	host.character.movement.move_input = Vector2.ZERO
	host.combat.reload_if_dry()


## Its walk is sealed: the task is resolved, so the controller re-decides.
func _resolve_blocked() -> void:
	behavior.task.resolved = true
	behavior.task.resolve_reason = "way blocked"
