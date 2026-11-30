extends UnitSuite
## Native unit suite (pure logic): the decision job's group piece, throw piece and grenade piece and
## the memo it holds, stepped by `DecisionBudget.frame_source` with no engine frames
## (`decision_job_suite` holds the rest of the job). A fake build ends in a fake `Snapshot` that
## hands the job steps of scripted kinds; the job runs one step per priced unit between the
## order-refusal step and the walk (the groups, the throw search, the throws it found), the
## callouts read again as the last of them ends, the last thing before the walk, and the
## walked-route memo held only while the pieces run together in a frame.

const Job := preload("res://scenes/ai/decision/decision_job.gd")
const Cadence := preload("res://scenes/ai/npc_cadence.gd")
const Fakes := preload("res://tests/_ai/job_fakes.gd")
const Builds := preload("res://tests/_ai/job_build_fakes.gd")

## The base of the frame the last test started on; each test starts on a frame of its own. An
## instance var, not a `static var`: one in a suite script crashes the 4.4.1 Windows engine at exit
## (tools/tests/test_suites_no_static_var.py).
var _next_base := 9000
var _frame := 0
var _perception: Fakes.FakePerception
var _planner: Fakes.FakePlanner
var _cadence: Cadence
var _job: RefCounted
## The game's pool and prices, put back after each test.
var _shipped := {}


func before_test() -> void:
	_shipped = Fakes.prices()
	Fakes.whole_prices()
	_next_base += 1000
	_frame = _next_base
	DecisionBudget.frame_source = func() -> int: return _frame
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
	DecisionBudget.frame_source = Callable()
	DecisionBudget.reset()
	Fakes.set_prices(_shipped)


func test_the_throw_search_is_a_piece_between_the_refusal_and_the_walk() -> void:
	DecisionBudget.cost_refusal = 1
	DecisionBudget.cost_throw_block = 1
	DecisionBudget.cost_throw_rank = 1
	DecisionBudget.cost_throw_route = 1
	var search := Builds.FakeSearch.new()
	search.kinds = [0, 0, 1, 2]  # two blocks of candidates, the rank pass, a route
	_perception.search = search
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
	var search := Builds.FakeSearch.new()
	search.kinds = [0, 0, 0, 1, 2]
	_perception.search = search
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(search.steps).is_equal(5)
	assert_int(_planner.begun).is_equal(1)


func test_the_walked_route_memo_is_held_only_while_pieces_run_together() -> void:
	DecisionPrices.cost_hostile = 1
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
	DecisionPrices.cost_hostile = 1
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
	DecisionBudget.cost_throw_block = 1  # the claim's unit is spent: the first step waits
	var search := Builds.FakeSearch.new()
	search.kinds = [0, 0]
	_perception.search = search
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(search.steps).is_equal(0)  # premise: the search is waiting for the pool
	# Its first step's kind was asked once, to price it; what the job needs next is that kind, not
	# a second ask (a real search lobs rays for it, outside the budget).
	assert_int(search.kind_calls).is_equal(1)


func test_the_group_piece_runs_between_the_refusal_and_the_throw_search_a_unit_a_step() -> void:
	DecisionBudget.cost_group_unit = 1
	var groups := Builds.FakeSearch.new()
	groups.done_kind = 2
	groups.kinds = [0, 0, 0, 1]  # three units of work, then the finish (free)
	_perception.groups = groups
	var search := Builds.FakeSearch.new()
	search.kinds = [0]
	_perception.search = search
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(groups.steps).is_equal(0)  # the pool's one unit went to the claim
	for expected in [1, 2]:
		_frame += 1
		_job.advance()
		assert_int(groups.steps).is_equal(expected)
		assert_int(search.steps).is_equal(0)  # the throw search waits for the groups
		assert_bool(_job.frozen()).is_true()
	_frame += 1
	_job.advance()  # the third unit, the free finish after it, and the search (free) after that
	assert_int(groups.steps).is_equal(4)
	assert_int(search.steps).is_equal(1)
	assert_int(_planner.begun).is_equal(1)


func test_the_claims_are_read_again_after_the_group_piece_not_before_it() -> void:
	DecisionBudget.cost_group_unit = 1
	var groups := Builds.FakeSearch.new()
	groups.done_kind = 2
	groups.kinds = [0, 0]
	_perception.groups = groups
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()
	assert_int(groups.steps).is_equal(1)
	assert_int(_perception.rereads).is_equal(0)  # a claim heard now is not read yet
	_frame += 1
	_job.advance()
	assert_int(_perception.rereads).is_equal(1)  # read as the last piece ends
	assert_int(_planner.begun).is_equal(1)


func test_the_grenade_piece_follows_the_throw_search_and_the_walk_waits_for_it() -> void:
	DecisionBudget.cost_group_unit = 1
	var grenades := Builds.FakeSearch.new()
	grenades.done_kind = 2
	grenades.kinds = [0, 0]  # one grenade kind's throw each
	_perception.grenades = grenades
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(grenades.steps).is_equal(0)
	_frame += 1
	_job.advance()
	assert_int(grenades.steps).is_equal(1)
	assert_int(_planner.begun).is_equal(0)
	assert_int(_perception.rereads).is_equal(0)
	_frame += 1
	_job.advance()
	assert_int(grenades.steps).is_equal(2)
	assert_int(_planner.begun).is_equal(1)
	assert_int(_perception.rereads).is_equal(1)


func test_a_decision_that_starts_below_the_root_builds_no_groups() -> void:
	DecisionBudget.cost_group_unit = 1
	_perception.entry = &"combat"  # a fight reads none of what the root does
	var groups := Builds.FakeSearch.new()
	groups.done_kind = 2
	groups.kinds = [0, 0]
	_perception.groups = groups
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(groups.steps).is_equal(0)
	assert_int(_planner.begun).is_equal(1)  # the walk began, the groups were never asked for


func test_noting_what_the_job_needs_next_does_not_ask_the_group_steps_again() -> void:
	DecisionBudget.cost_group_unit = 1  # the claim's unit is spent: the first step waits
	var groups := Builds.FakeSearch.new()
	groups.done_kind = 2
	groups.kinds = [0, 0]
	_perception.groups = groups
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	assert_int(groups.steps).is_equal(0)
	assert_int(groups.kind_calls).is_equal(1)  # priced once, not asked again to note the cost


func test_a_job_cancelled_in_its_group_piece_asks_the_group_steps_no_more() -> void:
	DecisionBudget.cost_group_unit = 1
	var groups := Builds.FakeSearch.new()
	groups.done_kind = 2
	groups.kinds = [0, 0, 0]
	_perception.groups = groups
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()
	assert_int(groups.steps).is_equal(1)  # in the group piece
	var asked: int = groups.kind_calls
	_job.cancel()
	assert_bool(_job.pending()).is_false()
	for i in 4:
		_frame += 1
		_job.advance()
	assert_int(groups.steps).is_equal(1)
	assert_int(groups.kind_calls).is_equal(asked)  # nothing asks the pool for its next unit
	assert_int(_planner.begun).is_equal(0)
	assert_int(_perception.rereads).is_equal(0)


func test_a_job_cancelled_in_its_grenade_piece_asks_the_grenade_steps_no_more() -> void:
	DecisionBudget.cost_group_unit = 1
	var grenades := Builds.FakeSearch.new()
	grenades.done_kind = 2
	grenades.kinds = [0, 0, 0]
	_perception.grenades = grenades
	assert_bool(_job.request(false)).is_true()
	_job.advance()
	_frame += 1
	_job.advance()
	assert_int(grenades.steps).is_equal(1)  # in the grenade piece
	var asked: int = grenades.kind_calls
	_job.cancel()
	assert_bool(_job.pending()).is_false()
	for i in 4:
		_frame += 1
		_job.advance()
	assert_int(grenades.steps).is_equal(1)
	assert_int(grenades.kind_calls).is_equal(asked)
	assert_int(_planner.begun).is_equal(0)
	assert_int(_perception.rereads).is_equal(0)
