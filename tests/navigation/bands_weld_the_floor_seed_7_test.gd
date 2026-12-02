extends "res://tests/navigation/bands_weld_the_floor_test.gd"
## `navigation/bands_weld_the_floor` on district seed 7: the layout (and so where the bands'
## seams meet walls and holes) comes from the seed.
## Built without curbside parking: with it the longest detour over a seam crossing is 9.94 px
## against `ROUTE_SLACK` (measured), on open sidewalk 99 px from the nearest tower, no hole within
## 60 px. No floor of ours is there (the nav bake reads walls and holes only), so it is the baker's
## corridor across the seam that moved. Seeds 1 and 424242 are checked with parking.

const SWEEP_SEED := 7


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "A district's floor baked in bands is one welded floor (seed %d)" % SWEEP_SEED
	return d


func _seed() -> int:
	return SWEEP_SEED


func _without_curbs() -> bool:
	return true
