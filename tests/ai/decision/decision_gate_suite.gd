extends UnitSuite
## Native unit suite (pure logic): the decision gate (`npc_cadence.gd`, #272), the rules of when an
## NPC decides and which answer still counts, with no world. `now` is the ms the test says it is.
##
## An order that overtakes the decision in flight and drops its leaf (LD5, LD6); a change of hostile
## belief, coalesced to one decision a window, the first contact apart; the wish a booking, a
## fitting walk and a refused claim leave behind.

const Gate := preload("res://scenes/ai/npc_cadence.gd")
const Job := preload("res://scenes/ai/decision/decision_job.gd")
const Fakes := preload("res://tests/_ai/job_fakes.gd")
## The reason a change of hostile belief decides for.
const BELIEF := "hostile belief changed"
## The belief window (s) the tests give the gate: 500 ms.
const WINDOW := 0.5
## Salient keys: nobody known, one hostile known, two, and the one engaged inside the house.
const NOBODY := "[]|-"
const ONE := "[7]|-"
const TWO := "[7, 9]|-"
const ENGAGED := "[7]|true"

var _gate: Gate
## The game's pool and prices, put back after each test.
var _shipped := {}


func before_test() -> void:
	super.before_test()
	_gate = Gate.new()
	_shipped = Fakes.prices()


func after_test() -> void:
	DecisionBudget.frame_source = Callable()
	DecisionBudget.reset()
	Fakes.set_prices(_shipped)
	await super.after_test()


## The gate's belief read with a target engaged or not (`untargeted`).
func _believes(key: String, now: int, untargeted := false) -> void:
	_gate.belief(key, now, WINDOW, untargeted)


## Seed the gate with nobody known, then force one change at `now`, which opens a window, and book
## its decision.
func _open_window(now: int) -> void:
	_believes(NOBODY, 0)
	_believes(ONE, now)
	_gate.booked(1.0)


func test_the_decide_timer_is_due_once_the_booked_interval_has_run_out() -> void:
	_gate.booked(1.0)
	assert_bool(_gate.tick(0.5)).is_false()
	assert_bool(_gate.tick(0.25)).is_false()
	assert_bool(_gate.tick(0.25)).is_true()


func test_a_wish_stands_with_its_reason_until_a_booking_counts_the_decision() -> void:
	assert_bool(_gate.forced).is_false()
	_gate.wish("attacked")
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal("attacked")
	_gate.booked(1.0)
	assert_int(_gate.decisions).is_equal(1)
	assert_str(_gate.decision_reason).is_equal("attacked")
	assert_bool(_gate.forced).is_false()
	assert_float(_gate.decide_timer).is_equal(1.0)
	_gate.booked(2.0)  # nothing forced it: the cadence did, whatever forced the one before
	assert_int(_gate.decisions).is_equal(2)
	assert_str(_gate.decision_reason).is_equal("cadence")
	assert_float(_gate.decide_timer).is_equal(2.0)


func test_a_fitting_walk_spends_the_wish_and_books_nothing() -> void:
	_gate.booked(1.0)
	_gate.wish("task resolved")
	_gate.spent()
	assert_bool(_gate.forced).is_false()
	assert_int(_gate.decisions).is_equal(1)
	assert_float(_gate.decide_timer).is_equal(1.0)


func test_an_order_overtakes_the_decision_begun_before_it() -> void:
	var fresh := Gate.new()
	fresh.order_taken()  # before any decision: none made with it yet
	assert_bool(fresh.overtaken()).is_true()
	fresh.booked(1.0)
	assert_bool(fresh.overtaken()).is_false()
	_gate.booked(1.0)  # a walk in flight
	assert_bool(_gate.overtaken()).is_false()
	_gate.order_taken()
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal("ordered")
	assert_bool(_gate.overtaken()).is_true()
	_gate.booked(1.0)  # the restart, made with the order
	assert_bool(_gate.overtaken()).is_false()


func test_a_leaf_from_a_walk_begun_before_the_order_is_dropped() -> void:
	_gate.booked(1.0)
	assert_bool(_gate.accepts_leaf()).is_true()
	_gate.order_taken()
	assert_bool(_gate.accepts_leaf()).is_false()  # its answer lands after the order: stale
	_gate.booked(1.0)
	assert_bool(_gate.accepts_leaf()).is_true()  # the decision made with the order


func test_the_adopted_decision_ends_the_wait_for_the_order() -> void:
	_gate.order_taken()
	assert_bool(_gate.accepts_leaf()).is_false()  # premise: awaited, no decision made with it yet
	_gate.adopted(NOBODY)  # no booking: only the adoption can end the wait
	assert_bool(_gate.accepts_leaf()).is_true()


func test_the_first_belief_read_only_seeds_the_gate() -> void:
	_believes(TWO, 1000, true)
	assert_bool(_gate.forced).is_false()
	_believes(TWO, 2000, true)
	assert_bool(_gate.forced).is_false()


func test_a_changed_belief_forces_a_decision_at_once_outside_a_window() -> void:
	_believes(ONE, 0)
	_believes(TWO, 1000)  # no window yet
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal(BELIEF)
	_gate.booked(1.0)
	_believes(ONE, 1500)  # the window it opened has just ended
	assert_bool(_gate.forced).is_true()


func test_changes_inside_the_window_coalesce_into_one_decision_at_its_end() -> void:
	_open_window(1000)  # to 1500
	_believes(TWO, 1100)
	_believes(ONE, 1200)
	_believes(ONE, 1499)
	assert_bool(_gate.forced).is_false()
	_believes(ONE, 1500)  # the window's end: the one decision it owes
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal(BELIEF)
	_gate.booked(1.0)
	_believes(ONE, 1600)
	assert_bool(_gate.forced).is_false()  # paid, once
	_believes(TWO, 1999)  # the forced one opened the next window, to 2000
	assert_bool(_gate.forced).is_false()
	_believes(TWO, 2000)
	assert_bool(_gate.forced).is_true()


func test_a_first_contact_with_no_target_does_not_wait_for_the_window() -> void:
	_open_window(1000)
	_believes(NOBODY, 1100)  # lost: waits for the window's end
	assert_bool(_gate.forced).is_false()
	_believes(ONE, 1200, true)
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal(BELIEF)


func test_a_first_contact_opens_no_window() -> void:
	_believes(NOBODY, 0)
	_believes(ONE, 1000, true)
	_gate.booked(1.0)
	_believes(TWO, 1100)
	assert_bool(_gate.forced).is_true()


func test_a_first_contact_while_a_target_is_engaged_waits_for_the_window() -> void:
	_open_window(1000)
	_believes(NOBODY, 1100)
	_believes(ONE, 1200, false)
	assert_bool(_gate.forced).is_false()


func test_a_forced_booking_consumes_the_belief_decision_owed() -> void:
	_open_window(1000)
	_believes(TWO, 1100)  # owed
	_gate.wish("attacked")
	_gate.booked(1.0)  # the reflex's decision weighed it
	_believes(TWO, 1500)
	assert_bool(_gate.forced).is_false()


func test_a_cadence_booking_leaves_the_belief_decision_owed() -> void:
	_open_window(1000)
	_believes(TWO, 1100)
	_gate.booked(1.0)  # not forced
	_believes(TWO, 1500)
	assert_bool(_gate.forced).is_true()


func test_adopting_a_decision_takes_its_target_as_no_change() -> void:
	_believes(ONE, 0)
	_gate.adopted(ENGAGED)  # the order adopted set the engaged contact
	_believes(ENGAGED, 1000)
	assert_bool(_gate.forced).is_false()


func test_adopting_before_the_first_belief_read_seeds_nothing() -> void:
	_gate.adopted(TWO)
	_believes(NOBODY, 1000)  # the seed: not a change from what was adopted
	assert_bool(_gate.forced).is_false()


## A refused claim books nothing: the wish, its reason and the elapsed timer stay with the gate, to
## be asked again, and the claim the job then makes books itself.
func test_a_refused_claim_keeps_its_wish_until_the_job_books_it() -> void:
	var frame := [20_000]
	DecisionBudget.frame_source = func() -> int: return frame[0]
	DecisionBudget.reset()
	Fakes.whole_prices()
	var job: RefCounted = Job.new()
	job.setup(Fakes.FakePerception.new(), Fakes.FakePlanner.new(), _gate)
	_gate.wish("attacked")
	assert_bool(DecisionBudget.take(1)).is_true()  # an NPC ahead took this frame's unit
	assert_bool(job.request(true, "attacked", 1.0)).is_false()
	assert_bool(_gate.forced).is_true()
	assert_str(_gate.force_reason).is_equal("attacked")
	assert_int(_gate.decisions).is_equal(0)
	assert_float(_gate.decide_timer).is_equal(0.0)
	frame[0] += 1
	assert_bool(job.request(true, "attacked", 1.0)).is_true()
	assert_bool(_gate.forced).is_false()
	assert_int(_gate.decisions).is_equal(1)
	assert_str(_gate.decision_reason).is_equal("attacked")
	assert_float(_gate.decide_timer).is_equal(1.0)
	job.cancel()
