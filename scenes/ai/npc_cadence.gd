extends RefCounted
## AI orchestrator: the decision gate, a part the controller builds once in its `_ready` and holds
## as `_cadence`. It owns the rules of when an NPC decides and which answer still counts: when the
## next decision is allowed (`tick`), why one is forced (`wish`, `order_taken`, `belief`), what a
## claimed decision books (`booked`), a wish the walk in flight already fits (`spent`), and an order
## that overtakes the decision in flight (`overtaken`, `accepts_leaf`, `adopted`). Its writers call
## these; they read its fields and assign none. It also keeps what the last snapshot held (its
## facts, global sections and option groups) for the observers' `debug_*` reads, written by the
## decision job.

## The reason a change of the hostile belief forces a decision for.
const BELIEF_CHANGED := "hostile belief changed"

## Seconds until the next decision is allowed.
var decide_timer := 0.0
## Force a decision now (task resolved or salient event).
var forced := false
## Why `forced` was last raised, kept (with `force_ms`) for the brain overlay.
var force_reason := ""
## When `force_reason` was raised (game msec, `GameClock.msec()`).
var force_ms := 0
## Decision walks started so far (`debug_state()["decisions"]`).
var decisions := 0
## Why the latest walk was started: the force reason, or "cadence"
## (`debug_state()["decision_reason"]`).
var decision_reason := ""
## `decisions` when an order was last taken, while its decision has not landed (-1: none awaited);
## the behaviour's side of the same wait is `Behavior.orders.await_next`.
var order_from := -1
## Known-hostile set + engaged contact's inside state, for edge detection.
var salient_key := ""
## Whether `salient_key` has been seeded.
var salient_init := false
## GameClock msec when the hostile-belief redecision window ends (0: no window open).
var belief_window_ms := 0
## Whether a belief change inside the window still owes one forced decision at its end.
var belief_pending := false
## The facts of the last decision snapshot, retained for `debug_state()`.
var last_facts := {}
## The state sections of the last decision snapshot (the global ones: `goal`, `order`, ...), the
## text Von reads in any question of the walk, retained for `debug_state()`.
var last_sections := {}
## Hostile ids that received per-target analysis in the last snapshot, for `debug_state()`.
var last_analysed: Array = []
## What builds the groups and facts of the last snapshot the walk has not read yet
## (`perception/snapshot/snapshot_demand.gd`); null before the first decision.
var last_demand: RefCounted = null


## Build the groups and facts of the last snapshot its walk did not read, so `last_facts` and the
## options hold everything an eager build would: the call of every reader that wants them all
## (`debug_state()`, `debug_zones()`). A no-op once built.
func complete() -> void:
	if last_demand != null:
		last_demand.complete()


## The option groups of the last snapshot, every one (`complete()` first): what `debug_zones()`
## flattens. Empty before the first decision.
func full_options() -> Dictionary:
	complete()
	return last_demand.groups if last_demand != null else {}


## Wish for a decision now: raise the force-decide flag and remember why and when, for the claim's
## rank and the brain debug overlay. It stands until a booking or a fitting walk spends it.
func wish(reason: String) -> void:
	forced = true
	force_reason = reason
	force_ms = GameClock.msec()


## An order was taken (`docs/leadership.md` LD5): decide at once, and any decision booked before now
## is overtaken until one made with the order lands.
func order_taken() -> void:
	wish("ordered")
	order_from = decisions


## The belief about hostiles as it is now (`key`, the behaviour's `salient_key`: who is known
## hostile and whether the engaged one is inside; `now`: game ms; `window`: s; `untargeted`: no
## contact is engaged). A change is worth interrupting a commitment for. The first read only seeds
## the key, so the initial state is no change. The first hostile known with no target forces at
## once; any other change forces at once outside a window, which it opens, and inside one waits as
## the single decision owed at its end. A forced booking pays what is owed (`booked`).
func belief(key: String, now: int, window: float, untargeted: bool) -> void:
	if not salient_init:
		salient_key = key
		salient_init = true
		return
	if key != salient_key:
		var first_known: bool = (untargeted
				and salient_key.begins_with("[]|")
				and not key.begins_with("[]|"))
		salient_key = key
		if first_known:
			# With no target this first contact is a reflex, not a change to debounce.
			wish(BELIEF_CHANGED)
		elif now < belief_window_ms:
			belief_pending = true
		else:
			_force_belief_change(now, window)
	elif belief_pending and now >= belief_window_ms:
		_force_belief_change(now, window)


## Count the decide timer down by `delta` (s): whether the decide cadence has elapsed.
func tick(delta: float) -> bool:
	decide_timer -= delta
	return decide_timer <= 0.0


## A decision was claimed: count it and why it began (the wish's reason, or "cadence"), spend the
## wish and allow the next one in `interval` s. A forced one consumes the pending belief decision:
## any forced reflex that starts now has already weighed that change.
func booked(interval: float) -> void:
	decisions += 1
	decision_reason = force_reason if forced else "cadence"
	if forced:
		belief_pending = false
	forced = false
	decide_timer = interval


## The walk in flight already fits what was wished for: the wish is spent, nothing is booked.
func spent() -> void:
	forced = false


## Whether an order taken since overtakes the latest decision booked: that one was begun before the
## order, so made without it. One begun after the order already weighs it.
func overtaken() -> bool:
	return order_from >= 0 and decisions <= order_from


## Whether the leaf of the walk that ends now still counts: not one of a walk begun before the order
## came, which its restart superseded (the one made with the order is on its way).
func accepts_leaf() -> bool:
	return not overtaken()


## A walk's leaf was adopted, so no order is awaited any more. The order just adopted sets (or
## clears) the engaged contact, which the salient key carries: that is not a change of belief about
## hostiles, and the decision just made already weighed what the NPC knows. So once seeded, the
## gate takes `key` (the behaviour's, after the leaf) as the belief, not to start another.
func adopted(key: String) -> void:
	order_from = -1
	if salient_init:
		salient_key = key


## Force the one belief-change decision a window allows and open the next window from `now`.
func _force_belief_change(now: int, window: float) -> void:
	belief_pending = false
	wish(BELIEF_CHANGED)
	belief_window_ms = now + roundi(window * 1000.0)
