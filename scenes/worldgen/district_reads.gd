class_name DistrictReads
## World Generation domain: the reads of what a generated district (`WorldGen.generate_district`)
## placed, as metadata of its root, beside `WorldGen`'s own (`house_of`, `district_rooms`,
## `district_bounds`). Test reads, but for the towers and the street floors the match stands its
## civilians by; the parking bays, published for whoever parks vehicles in them; and
## `get_checkpoints`, published for whatever builds a checkpoint's hardware and walks or drives
## through it.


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
## (asphalt: `role` `road` or `junction`), `sidewalk` (round the block `block`: `role` `block`, or
## `driveway` where it crosses to a lot) or `lot` (the asphalt of the block's parking lot), `rect`
## the piece's WORLD rect and `node` the floor that draws it.
static func get_district_street(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("streets", [])


## The parking lots of a generated `district`, block by block, as `{ block, position, side, angle,
## street, structure, worn, rect, aisle, driveway, mouth, lines, slants, fence, lamp_edge, lamps }`,
## rects in WORLD space: `angle` the bays' to the aisle, 90 (straight), 60 or 45; `position` `a`
## (beside the tower along its front street), `b` (beside it, the aisle running into the block) or
## `c` (behind it), `side` -1 or 1, `street` the unit vector toward the street it borders;
## `structure` `open`, `lamps` or `fence`, `worn` its paint; `rect` the lot (bays, aisle and the
## band round them), `driveway` the curb cut across the sidewalk, `mouth` the part of that sidewalk
## no lamp or clutter stands in; `lines` the painted `Rect2`s along the
## aisle (a straight lot's all) and `slants` the slanted side lines of angled bays, each a
## `PackedVector2Array([from, to])` centre line `line_width` wide, in the frame of `lines`; `fence`
## a fenced lot's fence runs (else empty), `lamp_edge` the band a lamp-lit lot's posts stand in
## (else a zero rect) and `lamps` the lot's own lamp posts, `{ pos, size }` (none unless
## `lamps`; the same as `get_lot_lamps` of its block, never in `get_streetlights`).
static func get_lots(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("lots", [])


## The lamp posts of the lit parking lots of a generated `district`, `{ pos, node, size, block }`,
## `pos` in WORLD space and `size` the post's footprint: apart from its street lamps.
static func get_lot_lamps(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("lot_lamps", [])


## The parking bays of a generated `district` as `{ rect, center, facing, angle, corners, variant,
## kind, block }`, the lots' first, then the curb bays, then the loading zones, in WORLD space:
## `angle` degrees between the bay's painted side (or end) lines and the way it is reached from (a
## lot's aisle: 90, 60 or 45; a curb bay: 90, its lines square to the curb), `corners` its four
## painted corners (a parallelogram; first the two on its back, the side away from that way, then
## the mouth corner beside the second and the one beside the first), `rect` their bounding box,
## `center` the parallelogram's centre (where a vehicle parks), `facing` the unit vector a parked
## vehicle's nose points, `variant` `compact`, `standard`
## or `large`. A lot's bay has `kind` `lot` and `block` the lot's block, its `facing` along the
## painted angle toward its back. A curb bay (a parked side of a road: `DistrictCurbs`) has `kind`
## `curb`, `block` the block whose sidewalk it borders (its back is that curb), `road` the road's
## index (0 to 3 the roads along y, left to right; 4 to 7 those along x, top to bottom) and `facing`
## along the curb, the way traffic drives in its lane: the vehicle parks parallel, which `kind` and
## `facing` say, not `angle`; its `rect` is its lane's width across and its variant's length along
## the curb. A loading zone (`DistrictLoading`) reads as a curb bay does but for its `variant` and
## `kind`, both `loading`, and its `block`, the one it serves: whose tower's front door it is by.
static func get_bays(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("bays", [])


## The security checkpoints of a generated `district`, in the order of their places, a copy: `[]`
## for a lone house or no district (`DistrictCheckpoints.plan`).
static func get_checkpoints(district: Node2D) -> Array:
	if district == null:
		return []
	return (district.get_meta("checkpoints", []) as Array).duplicate(true)


## The ground of each checkpoint of a generated `district`, in `get_checkpoints`' order, as
## `{ place, floors, back }`: `floors` its street pieces (`{ kind, role, rect, node, block,
## place }`, `role` `checkpoint_road` or `checkpoint_walk`; none of them in `get_district_street`,
## so outside `district_bounds`) and `back` `{ rect, node }`, the building closing its tunnel.
## (A test read.)
static func get_checkpoint_ground(district: Node2D) -> Array:
	if district == null:
		return []
	return district.get_meta("checkpoint_ground", [])
