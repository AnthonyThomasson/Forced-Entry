extends RefCounted
## AI PERCEPTION sub-domain — what a snapshot builds ahead of its walk, in steps a caller prices:
## the one stepper `Snapshot.prepare` and `Snapshot.steps_for` hand out. `prepare`'s runs, in order:
## the groups the root reads (a decision that starts at the root only), the `grenade_ready` search,
## the throws at the source it found one at (`GroupSteps`, `ThrowSearch`, `GroupSteps`); a stall's
## is the one run of its group. `next_kind()` says what the next step is, `step()` runs it.
##
## A run is asked of the snapshot only when its turn comes, never ahead: what asking it does for
## free (a count, `grenade_ready` false with no grenade in the pack, the clear-lob rays, a group's
## begin) happens inside the `next_kind()` that reaches it. The runs hand what they build back to
## the snapshot.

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

const GroupBuild := preload("res://scenes/ai/perception/snapshot/group_build.gd")
const ThrowSearch := preload("res://scenes/ai/perception/snapshot/throw_search.gd")
const ThrowScan := preload("res://scenes/ai/perception/throw_scan.gd")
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

## What makes each run still to be asked for, in order: each returns its run (null with nothing to
## run). The snapshot's, which they keep alive (the steps may outlive its other holders).
var _runs: Array[Callable] = []
## The run in hand (a `GroupSteps` or a `ThrowSearch`; null between runs).
var _run: RefCounted


## The runs built ahead of a walk, each asked of its maker in `runs` as its turn comes.
func ahead(runs: Array[Callable]) -> RefCounted:
	_runs = runs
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
		var make: Callable = _runs.pop_front()
		_run = make.call()
	return Kind.DONE


## Run the next step.
func step() -> void:
	if next_kind() != Kind.DONE:
		_run.step()


## What the run in hand's own `kind` (`ThrowScan.Kind` of a search, `GroupBuild.Kind` of groups) is
## as a step of this one (`UNMAPPED` for one the tables do not hold).
func _kind_of(kind: int) -> int:
	var kinds: Dictionary = SEARCH_KINDS if _run is ThrowSearch else GROUP_KINDS
	return kinds.get(kind, UNMAPPED)
