extends RefCounted
## Shared helper for the tests that hand a doorway geometry to the code under test without a house
## (not a test itself): `const DoorwayBuilder := preload("res://tests/_ai/doorway_builder.gd")`.

const DoorwayGeometry := preload("res://scenes/ai/perception/doorway_geometry.gd")


## A doorway geometry saying `fields` (keyed by its reads and its ground's, `doorway_geometry.gd`,
## `stack_ground.gd`); what it does not give reads as the default.
static func way(fields := {}) -> DoorwayGeometry:
	return DoorwayGeometry.new(fields)
