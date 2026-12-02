extends GameTest
## The parking lots of a district (#295, #296, interface 1): the seed gives 2 or 3 of the nine
## blocks a lot, the same one every time, its bays straight or angled (45 or 60 degrees to the
## aisle); every lot has at least one bay of each variant, each big enough for what it holds,
## facing away from its aisle at its painted angle and, angled, leaning away from the driveway,
## with the aisle clear for a car's length along its axis; a lot lies where its position says; its
## bays are lined, and what a fence or lamps would stand in keeps off the bays and aisle; over
## many seeds every position, angle, structure and worn or fresh paint occurs, the angle's draw
## shifting no other; and a block without a lot keeps its
## plan, turn, tower build, sidewalk marks and lamp and clutter draws, its tower against the street
## it faces, as in the district built with lots off, and the road's lane glyphs and junctions are
## marked as there. Read through `DistrictReads` (`get_lots`, `get_bays`, `get_towers`,
## `get_district_street`) and `WorldGen.get_streetlights` / `get_clutter`.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const SEEDS := 24
## The seeds built a second time (reproducible) and beside the district without lots.
const AGAIN := 6
const VARIANTS := ["compact", "standard", "large"]
const ANGLES := [90, 60, 45]
## A bay of each variant before it is angled (px, `docs/parking.md`): across and nose to tail.
const SIZES := {
	"compact": Vector2(126.0, 240.0),
	"standard": Vector2(226.0, 240.0),
	"large": Vector2(236.0, 280.0),
}
## A car's length (px): what a bay's mouth leaves clear along its axis before the aisle ends.
const BACK_OUT := 220.0
## The least width and depth of a bay (px), from the vehicles' own sizes (a car 220 x 110, a van
## 260 x 125) and, for the standard and large ones, the room a front door swings in whatever is
## parked beside, a neighbour touching the line's paint (a car's reaches 54.06 px out, a van's
## front-left 51.26, the line 4 px wide: 110 + 2 x 54.06 + 4, 125 + 2 x 51.26 + 4).
const LEAST := {
	"compact": Vector2(110.0, 220.0),
	"standard": Vector2(222.1, 220.0),
	"large": Vector2(231.5, 260.0),
}
## A compact bay is tight: no room for both a car's doors (px).
const COMPACT_MOST := 160.0


func describe() -> Dictionary:
	return {
		"name": "A district has two or three parking lots with bays of three variants",
		"description": "A seed gives 2-3 blocks a lot, the same each time, each with a bay of "
			+ "every variant big enough for its vehicle; blocks without one are as before.",
		"tags": ["worldgen", "district", "parking", "lot", "bay"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


## 2 or 3 lots on different blocks, and every bay one of some lot's.
func _check_count(t: TestContext, label: String, lots: Array, bays: Array) -> void:
	t.check(lots.size() in [2, 3], "%s has %d lots" % [label, lots.size()])
	var blocks := {}
	for lot: Dictionary in lots:
		blocks[lot["block"]] = true
	t.check(blocks.size() == lots.size(), "%s: two lots on one block" % label)
	for bay: Dictionary in bays:
		t.check(bay["kind"] == "lot", "%s: the bay at %s is no lot bay" % [label, bay["center"]])
		t.check(blocks.has(bay["block"]), "%s: a bay on block %d, no lot" % [label, bay["block"]])


## One lot's bays: each variant at least once, each big enough, a parallelogram inside the lot, off
## its aisle and the other bays, its nose pointing away from the aisle.
func _check_bays(t: TestContext, label: String, lot: Dictionary, bays: Array) -> void:
	var at := "%s: the lot of block %d" % [label, lot["block"]]
	var kinds := {}
	var seen: Array[PackedVector2Array] = []
	for bay: Dictionary in bays:
		var rect: Rect2 = bay["rect"]
		var one := "%s: the %s bay at %s" % [at, bay["variant"], rect]
		kinds[bay["variant"]] = true
		if not t.check(VARIANTS.has(bay["variant"]), "%s is of no variant" % one):
			continue
		var corners: PackedVector2Array = bay["corners"]
		if not t.check(corners.size() == 4, "%s has %d corners" % [one, corners.size()]):
			continue
		t.check(bay["angle"] == lot["angle"], "%s is at %s, its lot's %s" % [
			one, bay["angle"], lot["angle"],
		])
		t.check(ANGLES.has(bay["angle"]), "%s is at %s degrees" % [one, bay["angle"]])
		_check_parallelogram(t, one, bay)
		_check_size(t, one, bay)
		var aisle: Rect2 = lot["aisle"]
		var from_aisle := func(point: Vector2) -> float:
			return point.distance_to(point.clamp(aisle.position, aisle.end))
		var shape := Lots.shape(bay)
		t.check(
			from_aisle.call(shape["back"]) > from_aisle.call(shape["mouth"]),
			"%s stands with its back to the aisle" % one,
		)
		for corner: Vector2 in corners:
			t.check((lot["rect"] as Rect2).grow(0.5).has_point(corner), "%s is off its lot" % one)
		t.check(Lots.shared(Lots.quad(aisle), corners) < 1.0, "%s stands in the aisle" % one)
		t.check(
			not seen.any(
				func(other: PackedVector2Array) -> bool: return Lots.shared(corners, other) > 1.0,
			),
			"%s overlaps another bay" % one,
		)
		seen.append(corners)
	t.check(kinds.size() == VARIANTS.size(), "%s has only %s bays" % [at, kinds.keys()])


## The corners make a parallelogram, `rect` is their box, `center` their middle.
func _check_parallelogram(t: TestContext, one: String, bay: Dictionary) -> void:
	var c: PackedVector2Array = bay["corners"]
	t.check(
		(c[0] + c[2]).is_equal_approx(c[1] + c[3]),
		"%s: its corners %s are no parallelogram" % [one, c],
	)
	var box := Rect2(c[0], Vector2.ZERO)
	for corner: Vector2 in c:
		box = box.expand(corner)
	t.check(
		(
			box.position.is_equal_approx(bay["rect"].position)
			and box.size.is_equal_approx(bay["rect"].size)
		),
		"%s: its rect is not its corners' box" % one,
	)
	t.check(bay["center"].is_equal_approx((c[0] + c[2]) * 0.5), "%s: its centre" % one)


## The bay is at least as wide across its sides, and as long once the slant of its back is taken
## off its sides, as what it holds needs.
func _check_size(t: TestContext, one: String, bay: Dictionary) -> void:
	var shape := Lots.shape(bay)
	var radians := deg_to_rad(float(bay["angle"]))
	var width: float = shape["width"]
	var depth: float = float(shape["length"]) - width * cos(radians) / sin(radians)
	var least: Vector2 = LEAST[bay["variant"]]
	t.check(
		width > least.x and depth > least.y,
		"%s is too small (%.1f x %.1f)" % [one, width, depth],
	)
	if bay["variant"] == "compact":
		t.check(width < COMPACT_MOST, "%s is no tight bay" % one)
	var facing: Vector2 = bay["facing"]
	t.check(
		facing.is_equal_approx(-(shape["axis"] as Vector2)),
		"%s faces %s, off its sides" % [one, facing],
	)
	var painted := rad_to_deg(acos(minf(absf(facing.dot(shape["aisle"])), 1.0)))
	t.check(
		absf(painted - bay["angle"]) < 0.01,
		"%s faces %.2f degrees to its aisle, painted at %s" % [one, painted, bay["angle"]],
	)
	if bay["angle"] == 90:
		t.check(facing.x == 0.0 or facing.y == 0.0, "%s faces %s, not a unit axis" % [one, facing])


## The lot lies where its position says: against the sidewalk of its street, `a` and `b` beside the
## tower on its `side` along the front street, `c` behind the tower, on the street behind, its
## driveway at the `side` end.
func _check_position(
	t: TestContext,
	label: String,
	lot: Dictionary,
	tower: Dictionary,
	streets: Array,
) -> void:
	var at := "%s: the lot %s of block %d" % [label, lot["position"], lot["block"]]
	var out: Vector2 = tower["front"]["outward"][0]
	var street: Vector2 = lot["street"]
	var rect: Rect2 = lot["rect"]
	var behind: bool = lot["position"] == "c"
	t.check(street == (-out if behind else out), "%s borders the street %s" % [at, street])
	var area := Lots.pavement(streets, lot["block"]).grow(-Lots.SIDEWALK)
	var short := (
		area.end - rect.end if street.x + street.y > 0.0 else area.position - rect.position
	)
	t.check(absf(short.dot(street)) < 0.5, "%s is off its street's sidewalk" % at)
	if behind:
		_check_behind(t, at, lot, tower)
	else:
		_check_beside_tower(t, at, lot, tower)


## A `c` lot lies behind its tower, its driveway at the `side` end.
func _check_behind(t: TestContext, at: String, lot: Dictionary, tower: Dictionary) -> void:
	var out: Vector2 = tower["front"]["outward"][0]
	var middle := (lot["rect"] as Rect2).get_center()
	var from_tower := middle - (tower["rect"] as Rect2).get_center()
	t.check(from_tower.dot(out) < 0.0, "%s is not behind its tower" % at)
	var along := Vector2.RIGHT if out.y != 0.0 else Vector2.DOWN
	var drive: Vector2 = (lot["driveway"] as Rect2).get_center() - middle
	t.check(drive.dot(along) * lot["side"] > 0.0, "%s: its driveway's end" % at)


## An `a` or `b` lot stands wholly to one side of its tower along the front street: its `side`.
func _check_beside_tower(t: TestContext, at: String, lot: Dictionary, tower: Dictionary) -> void:
	var out: Vector2 = tower["front"]["outward"][0]
	var along := Vector2.RIGHT if out.y != 0.0 else Vector2.DOWN
	var rect: Rect2 = lot["rect"]
	var house: Rect2 = tower["rect"]
	var from := (rect.get_center() - house.get_center()).dot(along)
	var wide := (rect.size + house.size).dot(along) * 0.5
	t.check(from * lot["side"] > wide, "%s is not beside its tower on its side" % at)


## An `a` or `c` lot has one row of bays nosing away from its street, a `b` lot a row either side
## of an aisle running in from it; at an angle, each leans away from the driveway (a `b` lot's into
## the block from the street) by the angle's cosine.
func _check_noses(t: TestContext, label: String, lot: Dictionary, bays: Array) -> void:
	var at := "%s: the lot %s of block %d" % [label, lot["position"], lot["block"]]
	var street: Vector2 = lot["street"]
	var across := Vector2.RIGHT if street.y != 0.0 else Vector2.DOWN
	var radians := deg_to_rad(float(lot["angle"]))
	var noses := {}
	for bay: Dictionary in bays:
		var facing: Vector2 = bay["facing"]
		noses[facing] = true
		# The part of the nose across the aisle (toward the back) and the part along it (the lean).
		var lean: float
		if lot["position"] == "b":
			lean = facing.dot(-street)
			t.check(
				absf(absf(facing.dot(across)) - sin(radians)) < 0.0001,
				"%s: a nose %s is not at %s degrees" % [at, facing, lot["angle"]],
			)
		else:
			var drive: Vector2 = (lot["driveway"] as Rect2).get_center()
			var toward: float = (drive - bay["center"]).dot(across)
			lean = facing.dot(across) * -signf(toward)
			t.check(
				absf(facing.dot(street) + sin(radians)) < 0.0001,
				"%s: a nose %s is not at %s degrees" % [at, facing, lot["angle"]],
			)
		t.check(
			absf(lean - cos(radians)) < 0.0001,
			"%s: a nose %s leans %.3f, wanted %.3f away from the driveway" % [
				at,
				facing,
				lean,
				cos(radians),
			],
		)
	if lot["angle"] != 90:
		return
	if lot["position"] == "b":
		t.check(
			noses.size() == 2 and noses.has(across) and noses.has(-across),
			"%s: its rows nose %s" % [at, noses.keys()],
		)
	else:
		t.check(noses.keys() == [-street], "%s: its row noses %s" % [at, noses.keys()])


## From the mouth of each angled bay the way out along its axis stays inside the lot and off every
## bay for a car's length and ends in the aisle.
func _check_way_out(t: TestContext, label: String, lot: Dictionary, bays: Array) -> void:
	var at := "%s: the lot of block %d" % [label, lot["block"]]
	for bay: Dictionary in bays:
		if bay["angle"] == 90:
			continue
		var shape := Lots.shape(bay)
		var from: Vector2 = shape["mouth"]
		var one := "%s: the %s bay at %s" % [at, bay["variant"], from.round()]
		for step in range(1, int(BACK_OUT / 5.0) + 1):
			var point: Vector2 = from + shape["axis"] * 5.0 * step
			t.check(
				(lot["rect"] as Rect2).grow(0.5).has_point(point),
				"%s: %d px out leaves the lot" % [one, 5 * step],
			)
			t.check(
				not _in_a_bay(point, bays),
				"%s: %d px out is in a bay" % [one, 5 * step],
			)
		t.check(
			(lot["aisle"] as Rect2).grow(0.5).has_point(from + shape["axis"] * BACK_OUT),
			"%s: backing out is not in the aisle after %.0f px" % [one, BACK_OUT],
		)


## Whether `point` is inside a bay of `bays`.
func _in_a_bay(point: Vector2, bays: Array) -> bool:
	return bays.any(
		func(bay: Dictionary) -> bool: return Geometry2D.is_point_in_polygon(point, bay["corners"]),
	)


## A fenced lot has two runs, `WorldGenLotConfig.fence_depth` deep, along its sides that face
## neither its street nor its tower.
func _check_fence_sides(t: TestContext, at: String, lot: Dictionary) -> void:
	if lot["structure"] != "fence":
		return
	var street: Vector2 = lot["street"]
	var along := Vector2.RIGHT if street.y != 0.0 else Vector2.DOWN
	var to_tower: Vector2 = -street if lot["position"] == "c" else -along * lot["side"]
	var middle := (lot["rect"] as Rect2).get_center()
	var sides := {}
	for run_rect: Rect2 in lot["fence"]:
		var off := run_rect.get_center() - middle
		var upright := run_rect.size.x < run_rect.size.y
		var deep := minf(run_rect.size.x, run_rect.size.y)
		t.check(
			absf(deep - WorldGenLotConfig.fence_depth) < 0.1,
			"%s: its fence run is %.1f px deep" % [at, deep],
		)
		sides[Vector2(signf(off.x), 0.0) if upright else Vector2(0.0, signf(off.y))] = true
	t.check(
		sides.size() == 2 and not sides.has(street) and not sides.has(to_tower),
		"%s (%s): its fence is on %s" % [at, lot["position"], sides.keys()],
	)


## Whether `segment` (`[from, to]`) lies along the line from `a` to `b` and covers it.
func _covers(segment: PackedVector2Array, a: Vector2, b: Vector2) -> bool:
	var way := (b - a).normalized()
	var off := func(point: Vector2) -> float: return absf((point - a).cross(way))
	var past := [(segment[0] - a).dot(way), (segment[1] - a).dot(way)]
	return (
		off.call(segment[0]) < 0.5
		and off.call(segment[1]) < 0.5
		and minf(past[0], past[1]) < 0.5
		and maxf(past[0], past[1]) > (b - a).length() - 0.5
	)


## Each bay has a painted line along both its sides and its back (a straight lot's rects, an
## angled lot's slants for the sides) and none runs through it.
func _check_lines(t: TestContext, at: String, lot: Dictionary, bays: Array) -> void:
	var lines: Array = lot["lines"]
	var slants: Array = lot["slants"]
	t.check(slants.is_empty() == (lot["angle"] == 90), "%s: %d slanted lines" % [at, slants.size()])
	for bay: Dictionary in bays:
		var one := "%s: the bay at %s" % [at, bay["rect"]]
		var corners: PackedVector2Array = bay["corners"]
		for edge: Vector2 in [corners[0], corners[1], Lots.shape(bay)["back"]]:
			t.check(
				lines.any(func(line: Rect2) -> bool: return line.grow(0.5).has_point(edge)),
				"%s has no back line at %s" % [one, edge],
			)
		for side: Array in [[0, 3], [1, 2]]:
			t.check(
				_lined(lot, bay, corners[side[0]], corners[side[1]]),
				"%s has no line along its side %s" % [one, side],
			)
		var inside := Geometry2D.offset_polygon(corners, -3.0)
		for piece: PackedVector2Array in inside:
			for line: Rect2 in lines:
				t.check(
					Lots.shared(Lots.quad(line), piece) < 1.0,
					"%s: %s runs through it" % [one, line],
				)
			for seg: PackedVector2Array in slants:
				t.check(
					not _crosses(seg, piece),
					"%s: a slanted line %s runs through it" % [one, seg],
				)


## Whether a painted line of `lot` runs along the side of `bay` from `a` to `b`.
func _lined(lot: Dictionary, bay: Dictionary, a: Vector2, b: Vector2) -> bool:
	if bay["angle"] == 90:
		var middle := (a + b) * 0.5
		return (lot["lines"] as Array).any(
			func(line: Rect2) -> bool: return line.grow(0.5).has_point(middle),
		)
	return (lot["slants"] as Array).any(
		func(seg: PackedVector2Array) -> bool: return _covers(seg, a, b),
	)


## Whether `segment` has a point (every 4 px) inside `polygon`.
func _crosses(segment: PackedVector2Array, polygon: PackedVector2Array) -> bool:
	var length := segment[0].distance_to(segment[1])
	for step in range(0, int(length / 4.0) + 1):
		if Geometry2D.is_point_in_polygon(segment[0].move_toward(segment[1], 4.0 * step), polygon):
			return true
	return false


## A fenced lot's runs and a lamp-lit lot's lamp band lie in the lot off its bays and aisle, and
## no other lot has either.
func _check_data(t: TestContext, label: String, lot: Dictionary, bays: Array) -> void:
	var at := "%s: the lot of block %d" % [label, lot["block"]]
	_check_lines(t, at, lot, bays)
	var fence: Array = lot["fence"]
	var band: Rect2 = lot["lamp_edge"]
	t.check(fence.is_empty() != (lot["structure"] == "fence"), "%s: fence %s" % [at, fence])
	t.check(band.has_area() == (lot["structure"] == "lamps"), "%s: lamp edge %s" % [at, band])
	var held: Array = fence.duplicate()
	if band.has_area():
		held.append(band)
	for stands: Rect2 in held:
		t.check(
			(lot["rect"] as Rect2).grow(0.5).encloses(stands),
			"%s: %s leaves it" % [at, stands],
		)
		t.check(not Lots.meet(stands, lot["aisle"]), "%s: %s is in the aisle" % [at, stands])
		for bay: Dictionary in bays:
			t.check(
				not Lots.in_bay(stands, bay),
				"%s: %s is in a bay %s" % [at, stands, bay["rect"]],
			)


## The angle is its own draw: with every lot forced straight (`worldgen.lot_angles` off) each
## block's lot is the same in everything but its angle, and one drawn straight is as it was.
func _check_draws(t: TestContext, district_seed: int, seen: Dictionary) -> void:
	var was := WorldGenLotConfig.angles
	for block in District.GRID * District.GRID:
		WorldGenLotConfig.angles = true
		var drawn := DistrictLots.draw(district_seed, block)
		WorldGenLotConfig.angles = false
		var straight := DistrictLots.draw(district_seed, block)
		WorldGenLotConfig.angles = was
		var at := "seed %d, block %d" % [district_seed, block]
		t.check(straight["angle"] == 90, "%s: forced straight is at %s" % [at, straight["angle"]])
		for key: String in ["position", "side", "slide", "structure", "worn"]:
			t.check(drawn[key] == straight[key], "%s: the angle shifted the lot's %s" % [at, key])
		t.check(
			drawn["rows"].map(func(row: Dictionary) -> Array: return row["variants"])
			== straight["rows"].map(func(row: Dictionary) -> Array: return row["variants"]),
			"%s: the angle shifted the lot's bays" % at,
		)
		if drawn["angle"] == 90:
			t.check(str(drawn) == str(straight), "%s: a straight lot is not as it was" % at)
		seen["drawn %d" % drawn["angle"]] = true


## `DistrictLots.bay_corners` is one angled bay as the spec has it: the straight bay of its variant
## (a rectangle) turned, perpendicular width W across its sides, sides D + W cot long, back and
## mouth edges along the aisle (x), the back on y = 0, the nose leaning with `lean`.
func _check_corners(t: TestContext) -> void:
	for variant: String in VARIANTS:
		var size: Vector2 = SIZES[variant]
		var straight := DistrictLots.bay_corners(variant, 90)
		t.check(
			str(Array(straight)) == str([
				Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y),
			]),
			"a straight %s bay is %s, not its %s rectangle" % [variant, straight, size],
		)
		for angle in [45, 60]:
			var radians := deg_to_rad(float(angle))
			for lean in [1.0, -1.0]:
				var c := DistrictLots.bay_corners(variant, angle, lean)
				var one := "the %s bay at %d degrees leaning %s (%s)" % [variant, angle, lean, c]
				var side := c[3] - c[0]
				t.expect_near(
					side.length(),
					size.y + size.x / tan(radians),
					0.01,
					"%s: its sides" % one,
				)
				t.expect_near(
					absf((c[1] - c[0]).cross(side.normalized())),
					size.x,
					0.01,
					"%s: its width" % one,
				)
				t.check(
					c[0] == Vector2.ZERO and is_zero_approx(c[1].y),
					"%s: its back is off y = 0" % one,
				)
				t.check(
					c[1].x > 0.0 and is_equal_approx(c[2].y, c[3].y) and c[3].y > 0.0,
					"%s: its mouth" % one,
				)
				t.check((c[2] - c[1]).is_equal_approx(side), "%s: not a parallelogram" % one)
				t.expect_near(
					absf(rad_to_deg(side.angle_to(c[1] - c[0]))),
					180.0 - angle if lean > 0.0 else float(angle),
					0.01,
					"%s: its angle" % one,
				)
				var facing := DistrictLots.bay_facing(angle, lean)
				t.check(facing.is_equal_approx(-side.normalized()), "%s: faces %s" % [one, facing])
				t.check(
					signf(facing.x) == lean and facing.y < 0.0,
					"%s: its nose leans %s" % [one, facing],
				)


## What one district adds to what the sweep has seen.
func _note(seen: Dictionary, lots: Array) -> void:
	seen["count %d" % lots.size()] = true
	for lot: Dictionary in lots:
		seen["position %s" % lot["position"]] = true
		seen["position %s side %d" % [lot["position"], lot["side"]]] = true
		seen["angle %d position %s" % [lot["angle"], lot["position"]]] = true
		seen["structure %s" % lot["structure"]] = true
		seen["worn %s" % lot["worn"]] = true


## Every position (either side), structure, paint and count occurred.
func _check_seen(t: TestContext, seen: Dictionary) -> void:
	var wanted := ["count 2", "count 3", "worn true", "worn false"]
	for position in ["a", "b", "c"]:
		wanted.append("position %s side 1" % position)
		wanted.append("position %s side -1" % position)
		for angle in ANGLES:
			wanted.append("angle %d position %s" % [angle, position])
	for structure in ["open", "lamps", "fence"]:
		wanted.append("structure %s" % structure)
	for angle in ANGLES:
		wanted.append("drawn %d" % angle)
	for key: String in wanted:
		t.check(seen.has(key), "no %s in %d seeds" % [key, SEEDS])


## The reads of `again`, a second build of the seed of `first`, are the same.
func _check_same(t: TestContext, label: String, first: Node2D, again: Node2D) -> void:
	t.check(
		str(DistrictReads.get_lots(first)) == str(DistrictReads.get_lots(again)),
		"%s: the lots differ between two builds" % label,
	)
	t.check(
		str(DistrictReads.get_bays(first)) == str(DistrictReads.get_bays(again)),
		"%s: the bays differ between two builds" % label,
	)
	var difference := District.first_difference(District.digest(first), District.digest(again))
	t.check(difference == "", "%s: two builds differ: %s" % [label, difference])


## Each lane glyph of `streets`, in order, with the mark seed of the floor it lies on.
func _glyphs(streets: Array) -> Array:
	var out: Array = []
	for piece: Dictionary in streets:
		var marks: Dictionary = piece["node"].marks
		for glyph: Dictionary in marks["glyphs"]:
			out.append([glyph["side"], glyph["text"], marks["seed"]])
	return out


## The mark seed of each junction floor of `streets`, in order.
func _junction_seeds(streets: Array) -> Array:
	return streets.filter(
		func(piece: Dictionary) -> bool: return piece["role"] == "junction",
	).map(func(piece: Dictionary) -> int: return piece["node"].marks["seed"])


## The road is marked as with lots off (`pair` is the district and that one): the same lane glyphs
## on floors of the same seed and the same junctions; and no two street floors share a seed.
func _check_road_marks(t: TestContext, label: String, pair: Array) -> void:
	var streets: Array = pair.map(
		func(d: Node2D) -> Array: return DistrictReads.get_district_street(d),
	)
	var glyphs: Array = streets.map(_glyphs)
	t.check(not glyphs[1].is_empty(), "premise: %s has lane glyphs" % label)
	t.check(glyphs[0] == glyphs[1], "%s: the lane glyphs or their floors differ" % label)
	t.check(
		_junction_seeds(streets[0]) == _junction_seeds(streets[1]),
		"%s: the junctions are marked otherwise" % label,
	)
	var seeds := {}
	for piece: Dictionary in streets[0]:
		seeds[piece["node"].marks["seed"]] = true
	t.check(seeds.size() == streets[0].size(), "%s: two street floors share a seed" % label)


## The mark seed of each sidewalk floor of `district` in `walk`, by its place in it.
func _walk_seeds(district: Node2D, walk: Rect2, block: int) -> Dictionary:
	var out := {}
	for piece: Dictionary in DistrictReads.get_district_street(district):
		if piece["block"] == block:
			var at: Vector2 = (piece["rect"] as Rect2).position - walk.position
			out[at.round()] = piece["node"].marks["seed"]
	return out


## Each block without a lot in `district` is as it is in `plain` (the same seed, lots off).
func _check_unchanged(
	t: TestContext,
	label: String,
	district: Node2D,
	plain: Node2D,
	compared: Dictionary,
) -> void:
	t.check(
		DistrictReads.get_lots(plain).is_empty() and DistrictReads.get_bays(plain).is_empty(),
		"%s: lots off still has lots" % label,
	)
	var taken: Array = DistrictReads.get_lots(district).map(
		func(lot: Dictionary) -> int: return lot["block"],
	)
	for block in District.GRID * District.GRID:
		if taken.has(block):
			continue
		var at := "%s: block %d (no lot)" % [label, block]
		var now: Dictionary = DistrictReads.get_towers(district)[block]
		var then: Dictionary = DistrictReads.get_towers(plain)[block]
		t.check(
			now["plan"] == then["plan"] and now["turn"] == then["turn"],
			"%s changed its plan or turn" % at,
		)
		var built := District.first_difference(
			Lots.local_digest(now["node"]),
			Lots.local_digest(then["node"]),
		)
		t.check(built == "", "%s: its tower is built otherwise: %s" % [at, built])
		_check_front(t, at, district, now)
		compared["blocks"] = compared.get("blocks", 0) + 1
		_check_street_draws(t, at, [district, plain], block, compared)


## The tower stands against the edge of its block that its front faces: its rect's edge there is a
## sidewalk's depth in from the pavement's.
func _check_front(t: TestContext, at: String, district: Node2D, tower: Dictionary) -> void:
	var pavement := Lots.pavement(DistrictReads.get_district_street(district), tower["block"])
	var area := pavement.grow(-Lots.SIDEWALK)
	var out: Vector2 = tower["front"]["outward"][0]
	var rect: Rect2 = tower["rect"]
	var gap := absf((area.end - rect.end).dot(out)) if out.x + out.y > 0.0 else absf(
		(area.position - rect.position).dot(out)
	)
	t.check(gap < 0.5, "%s: its tower is %.1f px off the street it faces" % [at, gap])


## A block whose pavement is the same size with and without lots draws the same lamps and clutter
## in it. One may stand in only one of the two: where another block's doorway, moved by the grown
## grid, keeps it clear in the other.
func _check_street_draws(
	t: TestContext,
	at: String,
	pair: Array,
	block: int,
	compared: Dictionary,
) -> void:
	var walks: Array = pair.map(
		func(d: Node2D) -> Rect2:
			return Lots.pavement(DistrictReads.get_district_street(d), block),
	)
	if not (walks[0] as Rect2).size.is_equal_approx((walks[1] as Rect2).size):
		return
	var marked: Array = [0, 1].map(
		func(i: int) -> Dictionary: return _walk_seeds(pair[i], walks[i], block),
	)
	t.check(marked[0] == marked[1], "%s: its sidewalk is marked otherwise" % at)
	compared["walks"] = compared.get("walks", 0) + marked[0].size()
	var shift: Vector2 = (walks[1] as Rect2).position - (walks[0] as Rect2).position
	var clutter: Array = [0, 1].map(
		func(i: int) -> Dictionary: return Lots.clutter_in(pair[i], walks[i], block),
	)
	var lamps: Array = [0, 1].map(
		func(i: int) -> Dictionary: return Lots.lamps_in(pair[i], walks[i]),
	)
	for found: Array in [clutter, lamps]:
		for i in 2:
			var move := shift if i == 0 else -shift
			_check_kept(t, at, [found[i], found[1 - i]], pair[1 - i], [block, move, compared])


## Every piece of `found[0]` (`{ place: world position }`) is in `found[1]` too, or a doorway of
## another block's tower keeps its spot in `there`, the other district, clear. `where` is `[block,
## the move to the other district, compared]`.
func _check_kept(
	t: TestContext,
	at: String,
	found: Array,
	there: Node2D,
	where: Array,
) -> void:
	var compared: Dictionary = where[2]
	for key: String in found[0]:
		if (found[1] as Dictionary).has(key):
			compared["pieces"] = compared.get("pieces", 0) + 1
			continue
		t.check(
			Lots.other_door_keeps(there, where[0], found[0][key] + where[1]),
			"%s: %s is in one build only" % [at, key],
		)


## Every lot of `district` and its bays; what it has is noted in `seen`.
func _check_lots(t: TestContext, label: String, district: Node2D, seen: Dictionary) -> void:
	var lots := DistrictReads.get_lots(district)
	var bays := DistrictReads.get_bays(district)
	_check_count(t, label, lots, bays)
	var towers := DistrictReads.get_towers(district)
	var streets := DistrictReads.get_district_street(district)
	for lot: Dictionary in lots:
		var own := Lots.bays_of(bays, lot["block"])
		_check_bays(t, label, lot, own)
		_check_noses(t, label, lot, own)
		_check_way_out(t, label, lot, own)
		_check_position(t, label, lot, towers[lot["block"]], streets)
		_check_data(t, label, lot, own)
		_check_fence_sides(t, "%s: the lot of block %d" % [label, lot["block"]], lot)
	_note(seen, lots)


func run(t: TestContext) -> void:
	var seen := {}
	var compared := {}
	_check_corners(t)
	for district_seed in range(1, SEEDS + 1):
		var label := "seed %d" % district_seed
		_check_draws(t, district_seed, seen)
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_lots(t, label, district, seen)
		if district_seed <= AGAIN:
			var again := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
			_check_same(t, label, district, again)
			again.queue_free()
			var plain := Lots.without_lots(district_seed, "", t.world)
			_check_unchanged(t, label, district, plain, compared)
			_check_road_marks(t, label, [district, plain])
			plain.queue_free()
		district.queue_free()
		await t.frames(2)
	_check_seen(t, seen)
	t.require(
		compared.get("walks", 0) > 50, "premise: sidewalk marks were compared (%s)" % compared
	)
	t.require(
		compared.get("blocks", 0) > 20 and compared.get("pieces", 0) > 50,
		"premise: blocks without a lot were compared (%s)" % compared,
	)
