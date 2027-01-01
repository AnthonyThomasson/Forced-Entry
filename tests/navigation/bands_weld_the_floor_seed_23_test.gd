extends "res://tests/navigation/bands_weld_the_floor_test.gd"
## `navigation/bands_weld_the_floor` on district seed 23: the layout (and so where the bands'
## seams meet walls and holes) comes from the seed.
## Re-pinned for #343: built as the game builds it, curbside parking and angled lots on. With
## 340 px roads seed 23 welds within `ROUTE_SLACK` that way, and with the two switched off, as this
## ran before, a seam crossing detours 16 px (#323).

const SWEEP_SEED := 23


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "A district's floor baked in bands is one welded floor (seed %d)" % SWEEP_SEED
	return d


func _seed() -> int:
	return SWEEP_SEED
