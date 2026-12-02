extends "res://tests/navigation/bands_weld_the_floor_test.gd"
## `navigation/bands_weld_the_floor` on district seed 7: the layout (and so where the bands'
## seams meet walls and holes) comes from the seed.
## Built with curbside parking, like the seed-1 and 424242 runs: it was pinned off while its longest
## detour over a seam crossing was over `ROUTE_SLACK` with parking, and with the curb bays in the
## layout (their keepouts move the lamps and clutter, the nav holes) it is within it (measured).
## `ROUTE_SLACK` (2.0, from seven seeds at 1.3 at most) is under-calibrated whatever the curbs do:
## seed 23 (the other pinned seed) measures 4.83 px with parking on, seed 3 with parking on 16 px,
## and seed 14 with parking OFF 9.94 px: seed 3 and 14 were measured by hand, no test runs them. The
## slack is not recalibrated in this ticket.

const SWEEP_SEED := 7


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "A district's floor baked in bands is one welded floor (seed %d)" % SWEEP_SEED
	return d


func _seed() -> int:
	return SWEEP_SEED
