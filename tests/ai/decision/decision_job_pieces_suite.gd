extends UnitSuite
## Native unit suite (pure logic): the decision job's prepare stage, a stalled level's steps and
## the memo it holds, stepped by `DecisionBudget.frame_source` with no engine frames
## (`decision_job_suite` holds the rest of the job). A fake build ends in a fake `Snapshot` that
## hands the job a stepper of scripted kinds; the job runs one step per priced unit between the
## order-refusal step and the walk, the callouts read again as the stepper ends, the last thing
## before the walk, and the walked-route memo held only while the pieces run together in a frame.
## What the real stepper builds, in which order: `ai/decision/throw_groups_built_before_the_walk`.

const Job := preload("res://scenes/ai/decision/decision_job.gd")
const Cadence := preload("res://scenes/ai/npc_cadence.gd")
const Fakes := preload("res://tests/_ai/job_fakes.gd")
const Builds := preload("res://tests/_ai/job_build_fakes.gd")
const Kind := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd").Kind

## The base of the frame the last test started on; each test starts on a frame of its own. An
## instance var, not a `static var`: one in a suite script crashes the 4.4.1 Windows engine at exit
## (tools/tests/test_suites_no_static_var.py).
var _next_base := 9000
var _frame := 0
var _perception: Fakes.FakePerception
var _planner: Fakes.FakePlanner
var _cadence: Cadence
var _job: RefCounted


func before_test() -> void:
	super.before_test()
	Fakes.whole_prices()
	_next_base += 1000
	_frame = _next_base
	StaticLedger.override(DecisionBudget, &"frame_source", func() -> int: return _frame)
	DecisionBudget.reset()
	_perception = Fakes.FakePerception.new()
	_planner = Fakes.FakePlanner.new()
	_cadence = Cadence.new()
	_job = Job.new()
	_job.setup(_perception, _planner, _cadence)
	_job.reads = func() -> Dictionary: return { "goal": "goal", "activity": "", "engaged": 0 }
	_job.ongoing = func() -> bool: return false
	_job.refresh = func() -> Builds.FakeConfinement: return _perception.confinement


func after_test() -> void:
	DecisionBudget.reset()
	await super.after_test()


func test_the_throw_search_is_a_piece_between_the_refusal_and_the_walk() -> void:
	StaticLedger.override(DecisionBudget, &"cost_refusal", 1)
	StaticLedger.override(DecisionBudget, &"cost_throw_block", 1)
	StaticLedger.override(DecisionBudget, &"cost_throw_rank", 1)
	StaticLedger.override(DecisionBudget, &"cost_throw_route", 1)
	# Two blocks of candidates, the rank pass, a route.
	var search := _prepared([Kind.THROW_BLOCK, Kind.THROW_BLOCK, Kind.THROW_RANK, Kind.THROW_ROUTE])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()  # the refusal step
	assert_int(search.steps).is_equal(0)
	assert_bool(_job.frozen()).is_true()  # what it knows is still the build's
	for expected in [1, 2, 3]:
		_frame += 1
		_job.advance()
		assert_int(search.steps).is_equal(expected)
		assert_int(_planner.begun).is_equal(0)  # the walk waits for the search
		# A teammate's claim radioed during the search is not read yet: the callouts are read
		# again when the search ends, the last thing before the walk.
		assert_int(_perception.rereads).is_equal(0)
	_frame += 1
	_job.advance()
	assert_int(search.steps).is_equal(4)
	assert_int(_perception.rereads).is_equal(1)
	assert_int(_planner.begun).is_equal(1)  # the walk began as the search ended
	assert_bool(_job.frozen()).is_false()


func test_a_throw_search_costing_nothing_runs_whole_before_the_walk_in_the_claim_frame() -> void:
	var search := _prepared([
		Kind.THROW_BLOCK, Kind.THROW_BLOCK, Kind.THROW_BLOCK, Kind.THROW_RANK, Kind.THROW_ROUTE,
	])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(search.steps).is_equal(5)
	assert_int(_planner.begun).is_equal(1)


func test_the_walked_route_memo_is_held_only_while_pieces_run_together() -> void:
	StaticLedger.override(DecisionPrices, &"cost_hostile", 1)
	assert_bool(_job.request(false)).is_true()
	_job.advance()  # the start, and a build left half-built for a frame
	assert_object(_job.get("_walks")).is_null()  # nothing kept to the next frame
	assert_int(_perception.memos_held).is_equal(1)
	for i in 3:
		_frame += 1
		_job.advance()
	assert_int(_planner.begun).is_equal(1)  # premise: the walk has begun
	assert_object(_job.get("_walks")).is_null()
	assert_int(_perception.memos_held).is_equal(3)  # a frame the build ran in, not the walk


func test_an_event_during_a_build_is_not_weighed_by_it_and_does_not_restart_it() -> void:
	StaticLedger.override(DecisionPrices, &"cost_hostile", 1)
	_perception.confinement.label = "the house"
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_bool(_job.frozen()).is_true()  # premise: the build's start has run
	# A hostile is spotted meanwhile: the wish is forced, the world has changed.
	_cadence.wish("hostile belief changed")
	_perception.hostiles = 5
	_perception.confinement.label = "the street"
	assert_bool(_job.stale(&"root")).is_false()  # the same starting node: no restart
	assert_bool(_job.overtaken_by_order()).is_false()
	for i in 4:
		_frame += 1
		_job.advance()
	assert_int(_planner.begun).is_equal(1)  # premise: the walk has begun
	assert_int(_perception.builds.size()).is_equal(1)  # one build, not begun again for the event
	# Its start, its two hostiles, the retreat spots and its finish: the three more spotted since
	# were never weighed.
	assert_int(_perception.builds[0].steps).is_equal(5)
	assert_str(_planner.snapshot.confinement().label).is_equal("the house")


func test_noting_what_the_job_needs_next_does_not_run_the_throw_search_again() -> void:
	# The claim's unit is spent: the first step waits.
	StaticLedger.override(DecisionBudget, &"cost_throw_block", 1)
	var search := _prepared([Kind.THROW_BLOCK, Kind.THROW_BLOCK])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(search.steps).is_equal(0)  # premise: the search is waiting for the pool
	# Its first step's kind was asked once, to price it; what the job needs next is that kind, not
	# a second ask (a real stepper lobs rays for it, outside the budget).
	assert_int(search.kind_calls).is_equal(1)


func test_group_units_run_before_the_throw_block_a_unit_a_step() -> void:
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	# Three units of group work, the finish (free), then a block of the search (free here).
	var steps := _prepared([
		Kind.GROUP_UNIT, Kind.GROUP_UNIT, Kind.GROUP_UNIT, Kind.GROUP_FINISH, Kind.THROW_BLOCK,
	])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(steps.steps).is_equal(0)  # the pool's one unit went to the claim
	for expected in [1, 2]:
		_frame += 1
		_job.advance()
		assert_int(steps.steps).is_equal(expected)
		assert_bool(_job.frozen()).is_true()
	_frame += 1
	_job.advance()  # the third unit, the free finish after it, and the block after that
	assert_int(steps.steps).is_equal(5)
	assert_int(_planner.begun).is_equal(1)


func test_the_claims_are_read_again_after_the_group_units_not_before_them() -> void:
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	var steps := _prepared([Kind.GROUP_UNIT, Kind.GROUP_UNIT])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(1)
	assert_int(_perception.rereads).is_equal(0)  # a claim heard now is not read yet
	_frame += 1
	_job.advance()
	assert_int(_perception.rereads).is_equal(1)  # read as the last step ends
	assert_int(_planner.begun).is_equal(1)


func test_the_walk_waits_for_the_group_units_after_the_throw_block() -> void:
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	# A block of the search (free here), then one grenade kind's throw each.
	var steps := _prepared([Kind.THROW_BLOCK, Kind.GROUP_UNIT, Kind.GROUP_UNIT])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(steps.steps).is_equal(1)
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(2)
	assert_int(_planner.begun).is_equal(0)
	assert_int(_perception.rereads).is_equal(0)
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(3)
	assert_int(_planner.begun).is_equal(1)
	assert_int(_perception.rereads).is_equal(1)


func test_only_a_decision_that_starts_at_the_root_prepares_the_roots_groups() -> void:
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_array(_perception.roots).is_equal([true])
	_frame += 1
	_perception.entry = &"combat"  # a fight reads none of what the root does
	assert_bool(_job.request(true)).is_true()
	_job.advance()
	assert_array(_perception.roots).is_equal([true, false])


func test_noting_what_the_job_needs_next_does_not_ask_for_a_group_unit_again() -> void:
	# The claim's unit is spent: the first step waits.
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	var steps := _prepared([Kind.GROUP_UNIT, Kind.GROUP_UNIT])
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(steps.steps).is_equal(0)
	assert_int(steps.kind_calls).is_equal(1)  # priced once, not asked again to note the cost


func test_a_job_cancelled_in_its_group_units_asks_the_steps_no_more() -> void:
	_cancelled_in_prepare([Kind.GROUP_UNIT, Kind.GROUP_UNIT, Kind.GROUP_UNIT])


func test_a_job_cancelled_in_its_throw_search_asks_the_steps_no_more() -> void:
	StaticLedger.override(DecisionBudget, &"cost_throw_block", 1)
	_cancelled_in_prepare([Kind.THROW_BLOCK, Kind.THROW_BLOCK, Kind.GROUP_UNIT])


func test_a_stalled_level_runs_again_once_its_groups_steps_are_paid_for() -> void:
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	var need := { "name": "grenade_throws", "id": 7 }
	var steps := Builds.FakeSteps.new()
	steps.kinds = [Kind.GROUP_UNIT, Kind.GROUP_UNIT, Kind.GROUP_FINISH]
	_perception.stalled = steps
	_planner.stalls = [need]
	assert_bool(_job.request(false)).is_true()
	_job.advance()  # the walk begins and its first level stalls
	assert_array(_perception.needs).is_equal([need])
	assert_int(steps.steps).is_equal(0)  # the pool's unit went to the claim
	assert_bool(_job.walking()).is_true()
	assert_bool(_job.frozen()).is_false()
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(1)
	assert_int(_planner.stepped).is_equal(1)  # the level waits for its group
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(3)  # the second unit and the free finish
	assert_int(_planner.stepped).is_equal(2)  # and the level ran again
	assert_int(_perception.rereads).is_equal(1)  # the callouts are not read again for a stall


## A job whose prepare steps (`kinds`, each unit of a group or block priced one) are cancelled after
## the first one ran: they are asked no more, and no walk comes of it.
func _cancelled_in_prepare(kinds: Array) -> void:
	StaticLedger.override(DecisionBudget, &"cost_group_unit", 1)
	var steps := _prepared(kinds)
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()
	assert_int(steps.steps).is_equal(1)
	var asked: int = steps.kind_calls
	_job.cancel()
	assert_bool(_job.pending()).is_false()
	for i in 4:
		_frame += 1
		_job.advance()
	assert_int(steps.steps).is_equal(1)
	assert_int(steps.kind_calls).is_equal(asked)  # nothing asks the pool for its next unit
	assert_int(_planner.begun).is_equal(0)
	assert_int(_perception.rereads).is_equal(0)


## The next build's snapshot hands out prepare steps of `kinds`.
func _prepared(kinds: Array) -> Builds.FakeSteps:
	var steps := Builds.FakeSteps.new()
	steps.kinds = kinds
	_perception.prepared = steps
	return steps
