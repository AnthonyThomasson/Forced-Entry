class_name DistrictReads
## World Generation domain: the reads of what a generated district (`WorldGen.generate_district`)
## placed, as metadata of its root, beside `WorldGen`'s own (`house_of`, `district_rooms`,
## `district_bounds`). Test reads, but for the towers and the street floors the match stands its
## civilians by.


## The towers of a generated `district`, block 0 to 8 row by row (4 the house), each a dict of
## `block`, `plan`, `turn` (the quarter turns), `node` (the tower: a house node, `get_rooms` and the
## rest read it), `rect` (the bounds of its rooms), `front` (its front doorway), all in WORLD space,
## `wall` (its plan's wall thickness, half of it outside `rect`) and, from TowerDressing, `podium`
## (its band's pieces), `awning` and `sign` (the pieces over its front door).
static func get_towers(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("towers", [])


## The shells of a generated `district` as `{ rect, node, holder }`: `rect` the shell's WORLD rect,
## `node` its outer wall and `holder` the node holding all of it. (A test read.)
static func get_shells(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("shells", [])


## The street grid of a generated `district` as `{ kind, role, rect, node, block }`: `kind` `street`
## (asphalt: `role` `road` or `junction`) or `sidewalk` (round the block `block`), `rect` the
## piece's WORLD rect and `node` the floor that draws it.
static func get_district_street(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("streets", [])
