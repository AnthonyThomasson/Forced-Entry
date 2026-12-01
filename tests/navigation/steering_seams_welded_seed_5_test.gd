extends "res://tests/navigation/steering_seams_welded_test.gd"
## `navigation/steering_seams_welded` as built on district seed 5 (the sweep of seeds that
## nothing needs a seam cut in one line with its corners, or more rounds than `NavSeams` has), in
## its district without parking lots: with them this seed needs more rounds than that.

const SWEEP_SEED := 5


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "Every border between two steering tiles of district seed 5 is welded"
	d["timeout"] = 30.0
	return d


func configure(s: TestSetup) -> void:
	super.configure(s)
	# Lot districts exhaust NavSeams.MAX_ROUNDS (4) here; seed 26 already does without lots.
	s.switch(&"worldgen.lots", false)


func _seed() -> int:
	return SWEEP_SEED


func _stops() -> Array:
	return []
