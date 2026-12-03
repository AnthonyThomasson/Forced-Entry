extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: the match start of district seed 109.


func seed_of() -> int:
	return 109


func configure(s: TestSetup) -> void:
	super.configure(s)
	# Its hundred civilians all walk in the district without curbside parking: with it a sidewalk
	# by a bench holds three of them for the 15 s.
	s.switch(&"worldgen.curbs", false)
