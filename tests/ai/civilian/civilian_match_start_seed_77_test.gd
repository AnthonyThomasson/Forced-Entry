extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: the match start of district seed 77. Its lots are angled (#296): the
## block grows, and a civilian placed deep in it walks round the lot to the ring, not across it
## (CV5).


func seed_of() -> int:
	return 77
