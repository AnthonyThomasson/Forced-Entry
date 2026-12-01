extends RefCounted
## AI PERCEPTION sub-domain — what a snapshot builds ahead of its walk, in steps a caller prices:
## the one stepper `Snapshot.prepare` and `Snapshot.steps_for` hand out. `prepare`'s runs, in order:
## the groups the root reads (a decision that starts at the root only), the `grenade_ready` search,
## the throws at the source it found one at (`GroupSteps`, `ThrowSearch`, `GroupSteps`); a stall's
## is the one run of its group. `next_kind()` says what the next step is, `step()` runs it.
##
## A run is asked of the snapshot's builder only when its turn comes, never ahead: what asking it
## does for free (a count, `grenade_ready` false with no grenade in the pack, the clear-lob rays,
## a group's begin) happens inside the `next_kind()` that reaches it.

## What the next step is: a unit of a group's work, a group's finish, a block of the search's raw
## candidates, its rank pass, one route, or nothing (every run is over).
enum Kind {
	GROUP_UNIT,
	GROUP_FINISH,
	THROW_BLOCK,
	THROW_RANK,
	THROW_ROUTE,
	DONE,
}
## The runs of `prepare`.
enum Run {
	ROOT_GROUPS,
	THROW_SEARCH,
	THROWS,
}

const GroupBuild := preload("res://scenes/ai/perception/snapshot/group_build.gd")
const ThrowSearch := preload("res://scenes/ai/perception/snapshot/throw_search.gd")
const ThrowScan := preload("res://scenes/ai/perception/throw_scan.gd")
const ThrowSpots := preload("res://scenes/ai/perception/throw_spots.gd")
## What each kind a run says is as a step of this one: a search's, then a group build's.
const SEARCH_KINDS := {
	ThrowScan.Kind.BLOCK: Kind.THROW_BLOCK,
	ThrowScan.Kind.RANK: Kind.THROW_RANK,
	ThrowScan.Kind.ROUTE: Kind.THROW_ROUTE,
	ThrowScan.Kind.DONE: Kind.DONE,
}
const GROUP_KINDS := {
	GroupBuild.Kind.UNIT: Kind.GROUP_UNIT,
	GroupBuild.Kind.FINISH: Kind.GROUP_FINISH,
	GroupBuild.Kind.DONE: Kind.DONE,
}
## A run's kind that neither table holds: no kind of this stepper's, so it has no price (the job
## says so and runs it as free), never the run's end.
const UNMAPPED := -1

## The snapshot's builder, which the runs are asked of (held: the steps may outlive the snapshot).
var _demand: RefCounted
## The runs still to be asked for, in order (`Run`).
var _runs: Array[Run] = []
## The run in hand (a `GroupSteps` or a `ThrowSearch`; null between runs).
var _run: RefCounted


## The runs built ahead of a walk by `demand`, the root's groups among them with `root`.
func ahead(demand: RefCounted, root: bool) -> RefCounted:
	_demand = demand
	_runs.assign([Run.ROOT_GROUPS, Run.THROW_SEARCH, Run.THROWS])
	if not root:
		_runs.remove_at(0)
	return self


## The one run `run` (a `GroupSteps` or a `ThrowSearch`; null: none).
func only(run: RefCounted) -> RefCounted:
	_run = run
	return self


## What the next step is (`Kind`): works through what needs no price first, as the run in hand does,
## and asks for the next run as one ends.
func next_kind() -> int:
	while true:
		if _run != null:
			var kind := _kind_of(_run.next_kind())
			if kind != Kind.DONE:
				return kind
			_run = null
		if _runs.is_empty():
			break
		_run = _ask(_runs.pop_front())
	return Kind.DONE


## Run the next step.
func step() -> void:
	if next_kind() != Kind.DONE:
		_run.step()


## The run `run` as the builder makes it now, or null with nothing to run.
func _ask(run: Run) -> RefCounted:
	match run:
		Run.ROOT_GROUPS:
			return _demand.group_steps()
		Run.THROW_SEARCH:
			return _demand.throw_search(ThrowSpots.block_size)
	return _demand.grenade_steps()


## What the run in hand's own `kind` (`ThrowScan.Kind` of a search, `GroupBuild.Kind` of groups) is
## as a step of this one (`UNMAPPED` for one the tables do not hold).
func _kind_of(kind: int) -> int:
	var kinds: Dictionary = SEARCH_KINDS if _run is ThrowSearch else GROUP_KINDS
	return kinds.get(kind, UNMAPPED)
