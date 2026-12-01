extends RefCounted
## AI DECISION sub-domain: the last decision's record, what its snapshot held, a part the decision
## job builds once and holds as `last` (`decision_job.gd`), for the observers: the controller's
## `debug_*` reads and the investigate callout. The job writes it only as a build completes, so a
## half-built job that is dropped leaves it as it was. The observers read its facts, sections and
## analysed hostiles off `snapshot` (an order the job refuses shows in its `facts()`).
##
## A data part, no owner (ADR 0006).

## The last completed build's snapshot (an empty one before the first decision).
var snapshot := Snapshot.new()


## Build the groups and facts of the last snapshot its walk did not read, so its facts and options
## hold everything an eager build would: the call of every reader that wants them all
## (`debug_state()`, `debug_zones()`). A no-op once built.
func complete() -> void:
	snapshot.complete()


## The option groups of the last snapshot, every one (`complete()` first): what `debug_zones()`
## flattens. Empty before the first decision.
func full_options() -> Dictionary:
	complete()
	return snapshot.options()
