extends RefCounted
## AI DECISION sub-domain: ONE decision as a job the controller drives with `request(forced)` and a
## per-frame `advance()`: the claim on the budget's pool (`decision_budget.gd`), the snapshot build,
## the order-refusal step, the snapshot's prepare steps and the planner's walk, each piece priced in
## `DecisionBudget` and run only when the frame's pool allows. What is read when, the interrupt
## rules (`stale`, `frozen`) and the retry of a refused claim: `decision-job.md`.
##
## A data part, no owner (ADR 0006): it holds the perception, the planner and the cadence its
## controller hands it and three reads of the behaviour and reflexes as `Callable`s. What the last
## completed build held is its own part, `last`.

## Where the job is: claimed (its start still to run, paid for by the claim), building, taking its
## order-refusal step, running the snapshot's prepare steps (`PREPARE`: the groups the root reads,
## the search for a throw, the throws it found), walking, or building a group the walk's level
## stalled on (`STALL`) before the level runs again.
enum Stage {
	IDLE,
	CLAIMED,
	BUILD,
	REFUSAL,
	PREPARE,
	WALK,
	STALL,
}
## Whether `advance` is not running, running, or running with another round asked for.
enum Run {
	IDLE,
	BUSY,
	AGAIN,
}

## The snapshot build's piece kinds (`SnapshotBuild.Piece`), to price them.
const SnapshotBuild := preload("res://scenes/ai/perception/snapshot/snapshot_build.gd")
const Budget := preload("res://scenes/ai/decision/decision_budget.gd")
## What the last completed build held (`last`).
const DecisionRecord := preload("res://scenes/ai/decision/decision_record.gd")
const Roster := preload("res://scenes/ai/decision/decision_roster.gd")
## The kinds of a snapshot's steps (`PrepareSteps.Kind`), to price them.
const PrepareSteps := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")
## The planner's count of work, which a priced step is charged by.
const ThrowSpots := preload("res://scenes/ai/perception/throw_spots.gd")
const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")

## The planner that walks the snapshot, driven by this job (`driven`): the controller reads its
## config, signals and debug state through here.
var planner: Object
## The perception that builds the snapshot (`begin_sense`) and holds the order.
var perception: Object
## The decision gate (npc_cadence.gd): a claim is booked with it and it says whether an order
## overtakes the job.
var cadence: RefCounted
## What the last completed build held, for the observers (`decision_record.gd`).
var last := DecisionRecord.new()
## What a build starts from: `{ goal, activity, engaged }` (the goal as written, the behaviour's
## activity line, the engaged contact's id).
var reads: Callable
## Whether the behaviour's last choice is still running, read at the claim.
var ongoing: Callable
## The confinement refreshed from this tick's rules (the reflexes'), as an order is refused.
var refresh: Callable
var _stage := Stage.IDLE
var _build: RefCounted
## The steps in hand, in the prepare or stall stage, and their next one's kind.
var _cursor := Cursor.new()
## The doorway views' walked-route memo, held while the job's pieces run together in a frame
## (`hold_walks`), never kept between frames, nor into the walk.
var _walks: RefCounted
var _snapshot: Snapshot
## The id of the order the build started with ("": none): the refusal step judges that one.
var _order_seen := ""
## Whether `advance` is running (`Run`): a synchronous answer from Von must not run it again inside
## itself, but asks for another round once this one ends.
var _run_state := Run.IDLE
## The entry node the decision starts from, worked out at the claim: what a build is compared with.
var _entry: StringName = &"root"


## Wire the job to the perception, the planner and the cadence its controller holds (the three
## `Callable`s above are set by the controller too). The planner is driven from here on.
func setup(perception_: Object, planner_: Object, cadence_: RefCounted) -> void:
	perception = perception_
	planner = planner_
	cadence = cadence_
	planner.driven = true
	planner.piece_ready.connect(_on_piece_ready)


## Whether a decision is in flight: claimed, building or walking (the planner's walk may have ended
## on its own, a failed transport).
func pending() -> bool:
	if _stage == Stage.WALK:
		return planner.is_pending()
	return _stage != Stage.IDLE


## Whether the walk is under way (its snapshot built and handed to the planner).
func walking() -> bool:
	return (_stage == Stage.WALK or _stage == Stage.STALL) and planner.is_pending()


## Whether the build's START has run and its walk has not begun: what it knows is frozen, and a
## forced decision since has not been weighed in it.
func frozen() -> bool:
	return _stage == Stage.BUILD or _stage == Stage.REFUSAL or _stage == Stage.PREPARE


## Whether the job in flight no longer fits a situation that starts at node `entry`: a walk that
## started from another node, or a build whose claim-time facts started from another.
func stale(entry: StringName) -> bool:
	if walking():
		return planner.current_entry() != entry
	return pending() and _entry != entry


## Whether an order taken since overtakes the job in flight: one begun before it, which was made
## without it (the gate's `overtaken`). A job begun after the order already weighs it, and an event
## does not restart it for the order's sake again.
func overtaken_by_order() -> bool:
	return pending() and cadence.overtaken()


## Ask to begin a decision: claims its first piece, the build's start, from the frame's pool, at
## most one decision beginning in a physics frame whatever the pool holds, and behind the jobs in
## flight (`decision_roster.gd`). Claimed, any job in flight is dropped and a new one begins (its
## first piece runs on the next `advance`), and the job books the decision with the gate, the next
## one allowed in `interval` s (`tuning.decision.decide_interval`). Refused (the pool
## is spent, or a decision already began this frame), nothing changes: the job in flight carries on
## and the wish stands for the caller to ask again next frame. A cadence wish (`forced` false)
## never claims over a job in flight. `reason` ranks the claim in the pool's order
## (`decision_roster.gd`).
func request(forced: bool, reason := "cadence", interval := 0.0) -> bool:
	if pending() and not forced:
		return false
	var rank := Roster.rank_of(reason)
	if (not Roster.may_start()
			or not Budget.take(
				DecisionPrices.cost_start, Roster.owed(get_instance_id(), true, rank)
			)):
		return false
	cancel()
	Roster.began(get_instance_id(), rank)
	_stage = Stage.CLAIMED
	cadence.booked(interval)
	return true


## Drop the job in flight, its build and its walk, with no signal.
func cancel() -> void:
	planner.cancel()
	_build = null
	_cursor.take_up(null)
	_walks = null
	_snapshot = null
	_stage = Stage.IDLE
	Roster.leave(get_instance_id())


## The job's NPC does not think this frame (a service interaction holds its tick): no piece of its
## will run, so it owes the pool nothing now. `advance` notes its cost again on the next frame it
## runs.
func rest() -> void:
	if _stage != Stage.IDLE:
		Roster.note(get_instance_id(), 0)


## The job's NPC is gone (dead, or leaving the tree): it leaves the pool's roster without being
## dropped, so what it needed next holds no one up.
func release() -> void:
	Roster.leave(get_instance_id())


## Run the job in flight's pieces for as long as the frame's pool allows: the build's start, its
## hostiles and its finish, the order-refusal step, the prepare steps, then the walk's levels that
## Von has answered. Never run inside itself: a transport that answers at once asks for another
## round when this one ends.
func advance() -> void:
	if _run_state != Run.IDLE:
		_run_state = Run.AGAIN
		return
	_run_state = Run.AGAIN
	while _run_state == Run.AGAIN:
		_run_state = Run.BUSY
		_run()
	_run_state = Run.IDLE
	_walks = null
	if _stage == Stage.IDLE:
		Roster.leave(get_instance_id())
	else:
		Roster.note(get_instance_id(), _next_cost())


## One round of pieces: each stage's piece in turn, until one has to wait for the pool, for Von or
## the job is over.
func _run() -> void:
	var go := true
	while go:
		if _stage == Stage.WALK or _stage == Stage.IDLE:
			_walks = null
		elif _walks == null:
			_walks = perception.hold_walks()
		match _stage:
			Stage.CLAIMED:
				go = _start()
			Stage.BUILD:
				go = _build_piece()
			Stage.REFUSAL:
				go = _refusal()
			Stage.PREPARE:
				go = _prepare_piece()
			Stage.WALK:
				go = _walk_piece()
			Stage.STALL:
				go = _stall_piece()
			_:
				go = false


## The build's start, paid for by the claim.
func _start() -> bool:
	var read: Dictionary = reads.call()
	_build = perception.begin_sense(read["goal"], read["activity"], read["engaged"])
	var held: SquadOrder = perception.orders.current()
	_order_seen = held.id() if held != null else ""
	_entry = planner.entry_for(perception.quick_facts())
	_build.step()
	_stage = Stage.BUILD
	return true


## The build's next piece, when the pool allows.
func _build_piece() -> bool:
	if not _take(_build_cost()):
		return false
	_build.step()
	if _build.done():
		_complete_build()
	return true


## The order-refusal step, when the pool allows; the snapshot's prepare steps are taken in hand
## after it (the root's groups only for a decision that starts at the root: a fight or an order
## starts deeper and never reads them).
func _refusal() -> bool:
	if not _take(Budget.cost_refusal):
		return false
	_refuse_order()
	_cursor.take_up(_snapshot.prepare(_entry == &"root"))
	_stage = Stage.PREPARE
	return true


## The prepare steps, as the pool allows (`Snapshot.prepare`: built a lead, a doorway, a block of
## the search or a grenade kind a step, so the planner finds them in the snapshot, not one frame's
## heavy lump); the walk begins as they end. What the walk is told is read as it begins, not at the
## claim, the build and the steps after it having spread over frames: the radio callouts (a
## teammate's claim since is seen) and what it marks "(your current plan)".
func _prepare_piece() -> bool:
	if not _run_steps():
		return false
	_cursor.take_up(null)
	_snapshot.reread(perception.hearing.callouts())
	planner.begin(_snapshot, bool(ongoing.call()))
	_stage = Stage.WALK
	return true


## The walk's next level, when Von has answered and the pool allows.
func _walk_piece() -> bool:
	if not planner.is_pending():
		_stage = Stage.IDLE
		return false
	if not planner.has_piece() or not _take(Budget.cost_level):
		return false
	planner.step()
	var need: Dictionary = planner.stalled()
	if not need.is_empty():
		_cursor.take_up(_snapshot.steps_for(need))
		if _cursor.steps == null:
			# A level stalled on a group that is built: no step to take, and the level would stall
			# again at once. Build it whole, loudly (`push_error` fails every test through the log
			# gate), rather than freeze the walk on it.
			push_error(
				"DecisionJob: a level stalled on %s of %d, which has no steps"
				% [need["name"], need["id"]]
			)
			_build_whole(need)
			return true
		_stage = Stage.STALL
	return true


## The group `need` (`{ name, id }`) built whole, for a stall `steps_for` gave no steps for.
func _build_whole(need: Dictionary) -> void:
	_snapshot.group(need["name"], need["id"])


## The group the walk's level stalled on, built a priced step at a time; the level runs again as it
## is built (what is built is the whole build's: `group_piece_matches_whole`).
func _stall_piece() -> bool:
	if not _run_steps():
		return false
	_cursor.take_up(null)
	_stage = Stage.WALK
	return true


## Spend `cost` units of the pool, behind the jobs older than this one that have not had their
## turn in this frame.
func _take(cost: int) -> bool:
	return Budget.take(cost, Roster.owed(get_instance_id()))


## What the build's next piece costs. A kind with no price is a loud error (`push_error` fails every
## test through the log gate; the suite pins that every kind is priced) and then runs as free, not
## never: a shipped build keeps deciding rather than freezing an NPC's brain on a piece the pool
## cannot price.
func _build_cost() -> int:
	var cost := cost_of(_build.next_piece())
	if cost < 0:
		push_error("DecisionJob: a build piece of kind %d has no price" % _build.next_piece())
		return 0
	return cost


## The steps in hand, as many as the pool allows, each priced by `step_cost_of` (a kind with no
## price is a loud error run as free, as `_build_cost`): whether they are over.
func _run_steps() -> bool:
	while _cursor.steps != null:
		var kind: int = _cursor.steps.next_kind()
		_cursor.kind = kind
		if kind == PrepareSteps.Kind.DONE:
			return true
		var cost := step_cost_of(kind)
		if cost < 0:
			push_error("DecisionJob: a step of kind %d has no price" % kind)
			cost = 0
		if not _take(cost):
			return false
		var worked := ThrowSpots.work()
		_cursor.steps.step()
		Budget.charge(ThrowSpots.work() - worked, cost)
	return true


## Von answered a level: it runs at once when its price fits the pool, else on a later `advance`.
func _on_piece_ready() -> void:
	if _stage == Stage.WALK:
		advance()


## What a build's piece of `kind` (`SnapshotBuild.Piece`) costs, or -1 for a kind with no price:
## every kind is priced explicitly, so a piece added without a price is found at once and not run
## as if it cost a start.
func cost_of(kind: int) -> int:
	return DecisionPrices.of_piece(kind)


## What a step of `kind` (`PrepareSteps.Kind`) costs, or -1 for an unknown kind: a unit of a group's
## work (a lead, a doorway, one kind of grenade), its finish, which sorts and caps and costs
## nothing, or a block, the rank pass or a route of the throw search.
func step_cost_of(kind: int) -> int:
	match kind:
		PrepareSteps.Kind.GROUP_UNIT:
			return Budget.cost_group_unit
		PrepareSteps.Kind.GROUP_FINISH:
			return 0
		PrepareSteps.Kind.THROW_BLOCK:
			return Budget.cost_throw_block
		PrepareSteps.Kind.THROW_RANK:
			return Budget.cost_throw_rank
		PrepareSteps.Kind.THROW_ROUTE:
			return Budget.cost_throw_route
	return -1


## What the piece the job runs next costs: what it asks the pool to leave for it (0: nothing to
## run, as a walk that waits for Von).
func _next_cost() -> int:
	match _stage:
		Stage.BUILD:
			return maxi(0, cost_of(_build.next_piece()))
		Stage.REFUSAL:
			return Budget.cost_refusal
		Stage.PREPARE, Stage.STALL:
			return _steps_next_cost()
		Stage.WALK:
			return Budget.cost_level if planner.has_piece() else 0
	return 0


## What the steps' next one costs, from the kind they last said (`_cursor.kind`): they are not asked
## again outside the pool's budget.
func _steps_next_cost() -> int:
	if _cursor.steps == null or _cursor.kind < 0:
		return 0
	return maxi(0, step_cost_of(_cursor.kind))


## The build is over: what it holds is the last decision's, for the observers.
func _complete_build() -> void:
	_snapshot = _build.result()
	_build = null
	last.snapshot = _snapshot
	_stage = Stage.REFUSAL


## The order-refusal step: an order it cannot carry out (a room or doorway it does not know) is said
## so and dropped, and the walk is the NPC's own: its confinement holds no order's rules from this
## tick on, and in the snapshot the walk decides over (`Snapshot.refuse`).
func _refuse_order() -> void:
	var held: SquadOrder = perception.orders.current()
	if (held == null
			or held.id() != _order_seen
			or not (_snapshot.group("order")["options"] as Array).is_empty()):
		return
	perception.orders.end(held.id(), "refused")
	_snapshot.refuse(refresh.call().copy())


## The steps in hand and the kind of their next one as they last said it: asking prepares the step,
## so the job asks once and prices from `kind`.
class Cursor:
	extends RefCounted
	## A `PrepareSteps` (null: none to run).
	var steps: RefCounted
	## Their next step's kind (`PrepareSteps.Kind`, -1 before they have said).
	var kind := -1


	## Take `next` in hand, its next step's kind not yet asked.
	func take_up(next: RefCounted) -> void:
		steps = next
		kind = -1
