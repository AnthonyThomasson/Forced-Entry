extends Node2D
## Test probe (not a test): a wall-kind body (it is in the group of walls) that also carries a
## `look.art`, as a furniture piece does, to prove the mirror's finer hook key (`furniture:<art>`)
## is for furniture alone and never answers another kind. A plan handle (`TwinSpace.BODIES`).

var wall_thickness := 24.0
var look := Look.new()


func _init() -> void:
	add_to_group(TwinSpace.BODIES)
	add_to_group(TwinSpace.WALLS)


class Look:
	var art := "table"
