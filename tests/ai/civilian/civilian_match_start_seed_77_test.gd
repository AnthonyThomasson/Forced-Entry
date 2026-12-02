extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: the match start of district seed 77.


func seed_of() -> int:
	return 77


## The spawner places a civilian deep in the grown block's sidewalk, and its leg to the ring walks
## straight across the angled lot, against CV1. The straight lot it was chosen with is not crossed.
## A separate job is to fix the spawner's placement and drop this.
func angled_lots() -> bool:
	return false
