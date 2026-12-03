extends GameTest
## The paint and the traffic of the curb bays of a built district (#297, P14, split from
## `worldgen/district_curbs`): along each bay's road side a white line as long as the bay, across
## the lane at each end of it (but where a cut-in notch's curb closes the end), none in a gap
## between two groups, and a bay faces the way traffic drives in its lane. Read through the street
## floors' `StreetMarks` (`laid`) and the published bays (`DistrictReads.get_bays`).

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const BUILT := [3, 4, 5]


func describe() -> Dictionary:
	return {
		"name": "Curb bays are painted to their ends and face the way traffic drives",
		"description": "A built district's parking lanes carry each bay's road-side line and its "
			+ "end lines, none in the gaps, and each bay faces the way its lane's glyphs head.",
		"tags": ["worldgen", "district", "street", "parking", "curb", "paint"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"worldgen.curbs", true)


func run(t: TestContext) -> void:
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_paint(t, "seed %d" % district_seed, district_seed, district)
		_check_traffic(t, "seed %d" % district_seed, district)
		district.queue_free()
		await t.frames(2)


## The floors of a built district paint the curb bays: along each bay's road side a line as long as
## the bay, across the lane at each end of it (but where a cut-in notch's curb closes the end), and
## none in a gap between two groups.
func _check_paint(t: TestContext, label: String, district_seed: int, district: Node2D) -> void:
	var marks := _painted(district)
	t.check(not marks.is_empty(), "%s: no bay lines painted on parking lanes" % label)
	var layout := DistrictLayout.compute(district_seed, "")
	var bays := Curbs.curb_bays(district)
	var ended := 0
	for bay: Dictionary in bays:
		var rect: Rect2 = bay["rect"]
		var along_x: bool = bay["facing"].x != 0.0
		var painted := 0.0
		for mark: Rect2 in marks:
			var cut := mark.intersection(_road_side(rect, Curbs.kerb_of(bay), along_x))
			painted += cut.size.x if along_x else cut.size.y
		t.check(
			painted >= Curbs.across(rect, not along_x) - 1.0,
			"%s: %.1f px painted on the road side of the bay at %s" % [
				label,
				painted,
				rect.position,
			],
		)
		var notch: bool = Curbs.pick_of(layout, bay)["option"] == "cut_in"
		for head in [-1.0, 1.0]:
			if notch and not _flush(bay, bays, head):
				continue
			ended += 1
			t.check(
				_line_across(rect, along_x, head, marks),
				"%s: no line across the lane at the %s end of the bay at %s" % [
					label, "start" if head < 0.0 else "far", rect.position,
				],
			)
	t.check(ended > 0, "%s: no bay end to hold a line" % label)
	for gap: Rect2 in _gaps(bays):
		var hit := marks.any(func(mark: Rect2) -> bool: return mark.intersects(gap))
		t.check(not hit, "%s: paint in the gap %s between two groups" % [label, gap])


## Whether another curb bay of `bays` stands flush against the `head` end (-1 the start along the
## road, 1 the far end) of `bay`, in the same lane: a cut-in notch's inner bay ends, not its ends.
func _flush(bay: Dictionary, bays: Array, head: float) -> bool:
	var rect: Rect2 = bay["rect"]
	var along_x: bool = bay["facing"].x != 0.0
	var at := (rect.position.x if along_x else rect.position.y) if head < 0.0 else (
		rect.end.x if along_x else rect.end.y
	)
	for other: Dictionary in bays:
		if other == bay or other["road"] != bay["road"] or other["facing"] != bay["facing"]:
			continue
		var o: Rect2 = other["rect"]
		var same := absf(o.position.y - rect.position.y) < 0.5 if along_x else (
			absf(o.position.x - rect.position.x) < 0.5
		)
		var meets := (o.end.x if along_x else o.end.y) if head < 0.0 else (
			o.position.x if along_x else o.position.y
		)
		if same and absf(meets - at) < 0.5:
			return true
	return false


## Whether the paint `marks` covers the line across `rect`'s lane at its `head` end (a strip
## `LINE` thick centred on the end), along its whole width: sampled every 10 px.
func _line_across(rect: Rect2, along_x: bool, head: float, marks: Array[Rect2]) -> bool:
	var at := (rect.position.x if along_x else rect.position.y)
	if head > 0.0:
		at = rect.end.x if along_x else rect.end.y
	var from := rect.position.y if along_x else rect.position.x
	var width := rect.size.y if along_x else rect.size.x
	var samples := int(width / 10.0)
	for i in samples:
		var across := from + 5.0 + 10.0 * i + (width - samples * 10.0) * 0.5
		var point := Vector2(at, across) if along_x else Vector2(across, at)
		if not marks.any(func(mark: Rect2) -> bool: return mark.has_point(point)):
			return false
	return true


## Every bay line laid on the parking lanes' floors of `district`, in the world.
func _painted(district: Node2D) -> Array[Rect2]:
	var marks: Array[Rect2] = []
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer != null and piece["role"] == "curb_lane":
			for mark: Rect2 in layer.laid("bay"):
				marks.append(Rect2(mark.position + (piece["rect"] as Rect2).position, mark.size))
	return marks


## The strip a few px deep along the road side of the bay `rect`, whose kerb side is `toward`.
func _road_side(rect: Rect2, toward: Vector2, along_x: bool) -> Rect2:
	var wide := 6.0
	if along_x:
		var y := rect.position.y if toward.y > 0.0 else rect.end.y - wide
		return Rect2(rect.position.x, y, rect.size.x, wide)
	var x := rect.position.x if toward.x > 0.0 else rect.end.x - wide
	return Rect2(x, rect.position.y, wide, rect.size.y)


## The gaps between two groups of `bays` standing in one lane: the stretch between a bay and the
## next, a few px in from each, with no other bay in it.
func _gaps(bays: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for a: Dictionary in bays:
		for b: Dictionary in bays:
			var gap := _between(a, b)
			if gap.has_area() and bays.all(
				func(c: Dictionary) -> bool: return not (c["rect"] as Rect2).intersects(gap),
			):
				out.append(gap)
	return out


## The stretch between bay `a` and the next bay `b` along one lane of one road when the two are 8
## to 260 px apart, shortened 4 px at each end; an empty rect otherwise.
func _between(a: Dictionary, b: Dictionary) -> Rect2:
	var ra: Rect2 = a["rect"]
	var rb: Rect2 = b["rect"]
	var along_x: bool = a["facing"].x != 0.0
	if a["road"] != b["road"] or a["facing"] != b["facing"]:
		return Rect2()
	var same := ra.position.y == rb.position.y if along_x else ra.position.x == rb.position.x
	var gap := rb.position.x - ra.end.x if along_x else rb.position.y - ra.end.y
	if not same or gap < 8.0 or gap > 260.0:
		return Rect2()
	if along_x:
		return Rect2(ra.end.x + 4.0, ra.position.y, gap - 8.0, ra.size.y)
	return Rect2(ra.position.x, ra.end.y + 4.0, ra.size.x, gap - 8.0)


## A bay faces the way traffic drives in its lane: where a road tile beside a bay has a lane glyph
## heading the way the bay faces, the glyph lies in the half of the road on the bay's side.
func _check_traffic(t: TestContext, label: String, district: Node2D) -> void:
	var checked := 0
	var bays := Curbs.curb_bays(district)
	for piece: Dictionary in DistrictReads.get_district_street(district):
		if piece["role"] == "road":
			for glyph: Dictionary in _glyphs(piece):
				checked += _check_glyph(t, label, glyph, piece["rect"], bays)
	t.check(checked > 0, "%s: no bay faced a lane glyph" % label)


## The bays of `bays` beside the road tile `road` and facing the way `glyph` heads are on the side
## of the road the glyph's lane is on; how many.
func _check_glyph(
	t: TestContext,
	label: String,
	glyph: Dictionary,
	road: Rect2,
	bays: Array,
) -> int:
	var checked := 0
	for bay: Dictionary in bays:
		var toward := Curbs.beside(bay["rect"], road, glyph["along_x"])
		if toward == Vector2.ZERO or bay["facing"] != glyph["heading"]:
			continue
		checked += 1
		t.check(
			glyph["lower"] == (toward.x + toward.y > 0.0),
			"%s: the bay at %s faces %s, but that way's lane is on the other side" % [
				label, (bay["rect"] as Rect2).position, glyph["heading"],
			],
		)
	return checked


## The lane glyphs of the road floor `piece`: `[{ heading, lower, along_x }]`, `lower` whether the
## glyph lies in the half of the road past its middle (lower y, or x).
func _glyphs(piece: Dictionary) -> Array:
	var out: Array = []
	var layer: Node = piece["node"].get_node_or_null("StreetMarks")
	var entries: Array = piece["node"].marks["glyphs"]
	var road: Rect2 = piece["rect"]
	var along_x: bool = piece["node"].marks["along_x"]
	for i in entries.size():
		var centre := ((layer.laid("glyph")[i] as Rect2).get_center()) + road.position
		var middle := road.get_center()
		out.append({
			"heading": entries[i]["side"],
			"lower": (centre.y > middle.y) if along_x else (centre.x > middle.x),
			"along_x": along_x,
		})
	return out
