extends RefCounted
## Test helper: a perception and a planner the decision job suites (`decision_job_suite`,
## `decision_job_pieces_suite`) drive the job with, no engine: the perception makes
## `Fakes.FakeBuild`s and holds the order and the confinement, the planner walks level by level,
## each level waiting for a scripted answer (`answer`).

const Builds := preload("res://tests/_ai/job_build_fakes.gd")
const Budget := preload("res://scenes/ai/decision/decision_budget.gd")
const ThrowSpots := preload("res://scenes/ai/perception/throw_spots.gd")
## The build pieces' prices (`DecisionPrices`), by name.
const PIECE_PRICES := [
	"cost_start", "cost_hostile", "cost_spots", "cost_flanks", "cost_rest", "cost_ambush",
	"cost_retreat", "cost_finish",
]
## The pool and prices of `DecisionBudget`, by name (and the throw scan's block, `throw_block`).
const PRICES := [
	"per_frame", "cost_refusal",
	"cost_level", "cost_throw_block", "cost_throw_rank", "cost_throw_route", "cost_group_unit",
	"work_unit",
]


## The pool and prices as they stand now.
static func prices() -> Dictionary:
	var budget: Object = Budget
	var out := {}
	for name: String in PRICES:
		out[name] = budget.get(name)
	var pieces: Object = DecisionPrices
	for name: String in PIECE_PRICES:
		out[name] = pieces.get(name)
	out["throw_block"] = ThrowSpots.block_size
	return out


## Set `values` (by the names `prices` gives) through the `StaticLedger`.
static func set_prices(values: Dictionary) -> void:
	var budget: Object = Budget
	var pieces: Object = DecisionPrices
	for name: String in values:
		if name == "throw_block":
			StaticLedger.override(ThrowSpots, &"block_size", values[name])
		elif PIECE_PRICES.has(name):
			StaticLedger.override(pieces, name, values[name])
		else:
			StaticLedger.override(budget, name, values[name])


## The whole prices: a pool of one unit, the claim's start the one thing that costs, every later
## piece free, so a decision runs whole in the frame it was claimed (what a suite that steps
## pieces by hand starts from, then prices the pieces it means to).
static func whole_prices() -> void:
	set_prices({
		"per_frame": 1, "cost_start": 1, "cost_hostile": 0, "cost_spots": 0, "cost_flanks": 0,
		"cost_rest": 0, "cost_ambush": 0, "cost_retreat": 0, "cost_finish": 0,
		"cost_refusal": 0, "cost_level": 0, "cost_throw_block": 0, "cost_throw_rank": 0,
		"cost_throw_route": 0, "throw_block": 16, "cost_group_unit": 0,
	})


class FakePerception:
	extends RefCounted
	## The entry node the situation calls for now (`quick_facts`).
	var entry := &"root"
	var confinement := Builds.FakeConfinement.new()
	var orders := Builds.FakeOrders.new()
	var hearing := Builds.FakeHearing.new()
	var hostiles := 2
	## The kinds of the pieces of each hostile's analysis (`Builds.FakeBuild.run`).
	var run: Array = [1]
	## AMBUSH pieces each build holds (an ambush order's ranking in chunks).
	var ambush := 0
	var order_options: Array = []
	var builds: Array = []
	## The prepare steps the next build's snapshot hands out (null: none), whether each `prepare`
	## was asked for the root's groups, the steps a stall is given and the groups stalled on.
	var prepared: RefCounted
	var roots: Array = []
	var stalled: RefCounted
	var needs: Array = []
	var rereads := 0
	var memos_held := 0

	func hold_walks() -> RefCounted:
		memos_held += 1
		return RefCounted.new()

	func quick_facts() -> Dictionary:
		return { "entry": entry }

	func begin_sense(_goal: String, _activity: String, _engaged := 0) -> Builds.FakeBuild:
		var b := Builds.FakeBuild.new()
		b.perception = self
		b.hostiles = hostiles
		b.run = run
		b.ambush = ambush
		b.number = builds.size() + 1
		builds.append(b)
		return b


## A walk of `levels` levels: a level asks Von and waits for `answer()`, the last one finishes.
class FakePlanner:
	extends RefCounted
	signal decided(leaf: Dictionary)
	@warning_ignore("unused_signal")  # connected by the suites, never emitted here
	signal failed()
	signal piece_ready()
	var driven := false
	var levels := 2
	var snapshot: Snapshot
	var continuing := false
	var begun := 0
	var cancelled := 0
	var stepped := 0
	## Whether Von answers each level the moment it is asked (a stub transport), inside `step`.
	var answers_at_once := false
	## How deep `step` was ever nested in itself (a job that re-entered would make it 2).
	var most_nested := 0
	var _nested := 0
	## The groups the next levels stall on, one a `step`, before the level runs.
	var stalls: Array = []
	var _need := {}
	var _level := 0
	var _pending := false
	var _ready := false

	func begin(snap: Snapshot, ongoing: bool) -> void:
		snapshot = snap
		continuing = ongoing
		begun += 1
		_level = 0
		_pending = true
		_ready = true

	func is_pending() -> bool:
		return _pending

	func has_piece() -> bool:
		return _pending and _ready

	func stalled() -> Dictionary:
		return _need

	func current_entry() -> StringName:
		return &"root"

	func entry_for(facts: Dictionary) -> StringName:
		return facts["entry"]

	func cancel() -> void:
		if _pending:
			cancelled += 1
		_pending = false
		_ready = false

	func step() -> void:
		stepped += 1
		_need = {} if stalls.is_empty() else stalls.pop_front()
		if not _need.is_empty():
			return  # The level is put back, to run again.
		_nested += 1
		most_nested = maxi(most_nested, _nested)
		_ready = false
		_level += 1
		if _level >= levels:
			_pending = false
			decided.emit({ "path": ["leaf"] })
		elif answers_at_once:
			answer()
		_nested -= 1

	## Von's answer to the level asked.
	func answer() -> void:
		_ready = true
		piece_ready.emit()
