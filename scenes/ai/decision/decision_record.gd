extends RefCounted
## AI DECISION sub-domain: the last decision's record, what its snapshot held, a part the decision
## job builds once and holds as `last` (`decision_job.gd`), for the observers: the controller's
## `debug_*` reads and the investigate callout. The job writes it only as a build completes (and its
## order-refusal step writes `ordered` into `facts`), so a half-built job that is dropped leaves it
## as it was.
##
## A data part, no owner (ADR 0006).

## The facts of the last decision snapshot, retained for `debug_state()`.
var facts := {}
## The state sections of the last decision snapshot (the global ones: `goal`, `order`, ...), the
## text Von reads in any question of the walk, retained for `debug_state()`.
var sections := {}
## Hostile ids that received per-target analysis in the last snapshot, for `debug_state()`.
var analysed: Array = []
## What builds the groups and facts of the last snapshot the walk has not read yet
## (`perception/snapshot/snapshot_demand.gd`); null before the first decision.
var demand: RefCounted = null


## Build the groups and facts of the last snapshot its walk did not read, so `facts` and the options
## hold everything an eager build would: the call of every reader that wants them all
## (`debug_state()`, `debug_zones()`). A no-op once built.
func complete() -> void:
	if demand != null:
		demand.complete()


## The option groups of the last snapshot, every one (`complete()` first): what `debug_zones()`
## flattens. Empty before the first decision.
func full_options() -> Dictionary:
	complete()
	return demand.groups if demand != null else {}
