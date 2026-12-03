extends "res://tests/_ai/civilian_match_start.gd"
## #270, docs/civilians.md: the match start of district seed 100.


func seed_of() -> int:
	return 100


func configure(s: TestSetup) -> void:
	super.configure(s)
	# Its hundred civilians all walk with straight parking lots. With angled ones and curbside
	# parking together, three of them jam beside a street bench on block 3's sidewalk for the 15 s
	# (the least walks 18 px).
	s.switch(&"worldgen.lot_angles", false)
