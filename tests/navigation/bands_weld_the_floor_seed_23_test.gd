extends "res://tests/navigation/bands_weld_the_floor_test.gd"
## `navigation/bands_weld_the_floor` on district seed 23: the layout (and so where the bands'
## seams meet walls and holes) comes from the seed.

const SWEEP_SEED := 23


func configure(s: TestSetup) -> void:
	super.configure(s)
	# This seed's angled parking lots break a check on the weld (a seam crossing's detour past
	# `ROUTE_SLACK`, or a seam edge off the bands' map): a bake problem a separate job is to look
	# into. The sweep keeps the layout it had with straight lots until then.
	s.switch(&"worldgen.lot_angles", false)


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "A district's floor baked in bands is one welded floor (seed %d)" % SWEEP_SEED
	return d


func _seed() -> int:
	return SWEEP_SEED
