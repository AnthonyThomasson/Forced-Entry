extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: the match start of district seed 77.


func seed_of() -> int:
	return 77


## Its angled lot lies where a civilian walks across it; the straight one it was chosen with does
## not.
func angled_lots() -> bool:
	return false
