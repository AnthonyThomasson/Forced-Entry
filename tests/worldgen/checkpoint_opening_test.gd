extends GameTest
## Security checkpoints (#344), the opening: it is as wide as its road as built, parking lanes
## included, a sidewalk each side and, on the booth's side, room for the booth and gate. The shells
## beside it narrow and grow deeper, stay closed and overlap nothing; every other shell is as in a
## district without checkpoints. Read through `DistrictLayout.compute` (`checkpoints`, `shells`,
## `roads`) and `DistrictReads.get_checkpoints` / `get_shells` of a built district.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]
## The spec's numbers (px): the sidewalk's depth, a shell's wall, how deep the arms and the tunnel's
## mouth stand past the street's edge, an arm's motor post, the gate's opening.
const SIDEWALK := 80.0
const WALL := 12.0
const ARM := 290.0
const MOUTH := 600.0
const POST := 18.0
const GATE := 44.0
## Road widths no config default has.
const WIDTHS_ACROSS: Array[float] = [260.0, 340.0, 230.0, 250.0]
const WIDTHS_DOWN: Array[float] = [240.0, 280.0, 350.0, 220.0]
const DRIVING := 330.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's opening follows its road, between shells that stay closed",
		"description": "Plain, parked and re-configured roads: the opening is the built width, a "
			+ "sidewalk each side and the booth's room; the shells beside it narrow and deepen, "
			+ "overlap nothing, and no other shell changes.",
		"tags": ["worldgen", "district", "checkpoint", "shell"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	_sweep(t, "as configured")
	StaticLedger.override(WorldGenCurbConfig, &"driving_width", DRIVING)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", WIDTHS_ACROSS)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", WIDTHS_DOWN)
	_sweep(t, "other widths")
	StaticLedger.override(WorldGenCurbConfig, &"enabled", false)
	_sweep(t, "other widths, no parking")
	StaticLedger.override(WorldGenCheckpointConfig, &"side", -1)
	_sweep(t, "the booth on the other side")
	StaticLedger.override(WorldGenCheckpointConfig, &"side", 1)
	await _check_built(t)


## Every seed with all eight places open (and with two neighbouring ones alone) against the same
## district without checkpoints.
func _sweep(t: TestContext, label: String) -> void:
	var options := {}
	for district_seed: int in SEEDS:
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
		var closed := DistrictLayout.compute(district_seed, "")
		StaticLedger.override(WorldGenCheckpointConfig, &"enabled", true)
		for count: int in [2, Checkpoints.PLACES]:
			StaticLedger.override(WorldGenCheckpointConfig, &"count", count)
			var layout := DistrictLayout.compute(district_seed, "")
			var at := "%s, seed %d, %d open" % [label, district_seed, count]
			var beside := {}
			for record: Dictionary in layout["checkpoints"]:
				var name := "%s, place %d" % [at, record["place"]]
				var road := _road(layout, record)
				options[road["option"]] = true
				_check_frame(t, name, layout, record, road)
				_check_width(t, name, record, road)
				_check_furniture_room(t, name, record)
				for i: int in _beside(t, name, layout["shells"], record):
					beside[i] = true
			_check_others(t, at, closed["shells"], layout, beside)
			_check_apart(t, at, layout)
	if label == "as configured":
		for option: String in ["none", "one", "both", "cut_in"]:
			t.check(options.has(option), "%s: no opening on a %s road" % [label, option])


## The road of `record` as `layout` built it: `{ option, start, width, centre, drive, along_y }`,
## `start` where it begins across itself, `centre` and `drive` the middle and width of its driving
## lanes there, read off its road tiles.
func _road(layout: Dictionary, record: Dictionary) -> Dictionary:
	var road: int = record["road"]
	var along_y := road < 4
	var axis := "across" if along_y else "down"
	var k := road % 4
	var width: float = layout["roads"][axis][k]
	var start := _start_of(layout, along_y, k)
	var lanes := Vector2.ZERO
	for piece: Dictionary in layout["streets"]:
		var span := _span(piece["rect"], along_y)
		if piece["role"] == "road" and span.x >= start - 0.5 and span.y <= start + width + 0.5:
			lanes = span
	return {
		"option": layout["curbs"][axis][k]["option"],
		"start": start,
		"width": width,
		"centre": (lanes.x + lanes.y) * 0.5,
		"drive": lanes.y - lanes.x,
		"along_y": along_y,
	}


## Where `rect` lies across a road along y (`along_y`) or along x: `Vector2(from, to)`.
func _span(rect: Rect2, along_y: bool) -> Vector2:
	return Vector2(rect.position.x, rect.end.x) if along_y else Vector2(rect.position.y, rect.end.y)


## Where road `k` of one way begins across itself: the `k`th of the junctions' distinct places.
func _start_of(layout: Dictionary, along_y: bool, k: int) -> float:
	var lines: Array = []
	for piece: Dictionary in layout["streets"]:
		if piece["role"] != "junction":
			continue
		var from := _span(piece["rect"], along_y).x
		if not lines.has(from):
			lines.append(from)
	lines.sort()
	return lines[k]


## The frame: a quarter turn, not mirrored, -y out of the district, its origin on the street's edge
## at the middle of the driving lanes.
func _check_frame(
	t: TestContext,
	at: String,
	layout: Dictionary,
	record: Dictionary,
	road: Dictionary,
) -> void:
	var frame: Transform2D = record["frame"]
	var outward: Vector2 = record["outward"]
	t.check(
		frame.determinant() == 1.0 and frame.basis_xform(Vector2.UP) == outward
			and (frame.basis_xform(Vector2.RIGHT).abs() in [Vector2(1, 0), Vector2(0, 1)]),
		"%s: the frame %s is no quarter turn toward %s" % [at, frame, outward],
	)
	var extent: Rect2 = layout["extent"]
	var edge := extent.end if outward.x + outward.y > 0.0 else extent.position
	var origin := frame.origin
	var across := origin.x if road["along_y"] else origin.y
	var out := origin.dot(outward.abs())
	t.check(is_equal_approx(out, edge.dot(outward.abs())), "%s: the origin %s is off the edge"
		% [at, origin])
	t.expect_near(across, road["centre"], 0.01, "%s: the origin across the road" % at)
	t.expect_near(record["half"], road["drive"] * 0.5, 0.01, "%s: half the driving width" % at)


## The opening: a sidewalk each side of the built road, and on the booth's side enough besides for a
## motor post, the booth and the gate.
func _check_width(t: TestContext, at: String, record: Dictionary, road: Dictionary) -> void:
	var frame: Transform2D = record["frame"]
	var sides: Array = []
	for x: float in [record["left"], record["right"]]:
		var p := frame * Vector2(x, 0.0)
		sides.append(p.x if road["along_y"] else p.y)
	sides.sort()
	var before: float = road["start"] - sides[0]
	var after: float = sides[1] - (road["start"] + road["width"])
	var far := minf(before, after)
	var gate_side := maxf(before, after)
	t.expect_near(far, SIDEWALK, 0.01, "%s: the sidewalk away from the booth" % at)
	var side: float = record["side"]
	var edge: float = record["right"] if side > 0.0 else -record["left"]
	t.check(gate_side >= SIDEWALK, "%s: the booth's side is %.0f" % [at, gate_side])
	t.check(
		edge - record["half"] >= POST + record["booth"].size.x + GATE,
		"%s: %.0f px past the lanes is no room for the post, booth and gate" % [at, edge],
	)


## What stands in the opening, in its own frame: the booth off the lanes and the posts, one gate
## between it and the wall, the line on the city's side of the arms and the gate.
func _check_furniture_room(t: TestContext, at: String, record: Dictionary) -> void:
	var side: float = record["side"]
	var half: float = record["half"]
	var booth: Rect2 = record["booth"]
	var near := booth.position.x if side > 0.0 else -booth.end.x
	var past := booth.end.x if side > 0.0 else -booth.position.x
	var gate: Dictionary = record["gate"]
	var from: float = gate["from"] if side > 0.0 else -gate["to"]
	var to: float = gate["to"] if side > 0.0 else -gate["from"]
	var wall: float = record["right"] if side > 0.0 else -record["left"]
	t.check(near >= half + POST, "%s: the booth %s meets the lanes or a post" % [at, booth])
	t.check(booth.end.y < record["line_y"] + 10.0 and booth.position.y > record["mouth_y"],
		"%s: the booth %s is out of place" % [at, booth])
	t.expect_near(to - from, GATE, 0.01, "%s: the gate's width" % at)
	t.check(from >= past - 0.01 and to <= wall, "%s: the gate %.0f to %.0f" % [at, from, to])
	t.expect_near(record["arm_y"], -ARM, 0.01, "%s: the arms" % at)
	t.expect_near(record["mouth_y"], -MOUTH, 0.01, "%s: the mouth" % at)
	t.check(record["end_y"] <= record["mouth_y"] - 300.0, "%s: a short tunnel" % at)
	# The arms' posts are 22 deep; the gate's leaf swings away from the city.
	t.check(
		record["line_y"] >= record["arm_y"] + 11.0 and record["line_y"] > gate["y"]
			and record["line_y"] < 0.0,
		"%s: the line at %.0f" % [at, record["line_y"]],
	)


## The two shells beside `record`'s opening, by index: their faces are the opening's sides and they
## reach past the tunnel's end.
func _beside(t: TestContext, at: String, shells: Array, record: Dictionary) -> Array:
	var frame: Transform2D = record["frame"]
	var out: Array = []
	for x: float in [record["left"] - WALL * 0.5, record["right"] + WALL * 0.5]:
		var probe := frame * Vector2(x, -100.0)
		var found := -1
		for i in shells.size():
			var own: Rect2 = frame.affine_inverse() * (shells[i] as Rect2)
			var edge := own.end.x if x < 0.0 else own.position.x
			if absf(edge - x) < 0.01 and own.position.y < -100.0 and own.end.y > -100.0:
				found = i
		if t.check(found >= 0, "%s: no shell's wall at %s" % [at, probe]):
			var own: Rect2 = frame.affine_inverse() * (shells[found] as Rect2)
			t.check(own.position.y < record["end_y"], "%s: shell %d at %.0f not past %.0f" % [
				at, found, own.position.y, record["end_y"],
			])
			out.append(found)
	return out


## Shells beside no opening are as they were; those beside one only lose ground sideways and gain
## it outward.
func _check_others(t: TestContext, at: String, closed: Array, layout: Dictionary,
		beside: Dictionary) -> void:
	var shells: Array = layout["shells"]
	t.check(shells.size() == closed.size(), "%s: %d shells" % [at, shells.size()])
	for i in mini(shells.size(), closed.size()):
		if not beside.has(i):
			t.check(shells[i] == closed[i], "%s: shell %d changed" % [at, i])
			continue
		var size: Vector2 = (shells[i] as Rect2).size
		t.check(minf(size.x, size.y) > 200.0, "%s: shell %d is a sliver %s" % [at, i, shells[i]])


## No shell, tunnel end or street floor lies over another.
func _check_apart(t: TestContext, at: String, layout: Dictionary) -> void:
	var rects: Array = []
	for i in layout["shells"].size():
		rects.append(["shell %d" % i, layout["shells"][i]])
	for i in layout["checkpoint_backs"].size():
		rects.append(["tunnel end %d" % i, layout["checkpoint_backs"][i]])
	var floors: Array = layout["checkpoint_floors"] + layout["streets"]
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var cut := (rects[i][1] as Rect2).intersection(rects[j][1])
			t.check(cut.size.x < 0.5 or cut.size.y < 0.5,
				"%s: %s meets %s" % [at, rects[i][0], rects[j][0]])
		for piece: Dictionary in floors:
			var cut := (rects[i][1] as Rect2).intersection(piece["rect"])
			t.check(cut.size.x < 0.5 or cut.size.y < 0.5,
				"%s: %s meets a %s floor" % [at, rects[i][0], piece["role"]])


## A built district's shells stand where the layout says, closed, and its records are the layout's,
## moved into the world.
func _check_built(t: TestContext) -> void:
	StaticLedger.override(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	StaticLedger.override(WorldGenCurbConfig, &"enabled", true)
	var district := WorldGen.generate_district(SEEDS[0], "", District.ENTRANCE, t.world)
	var shells := DistrictReads.get_shells(district)
	for i in shells.size():
		var shell: Dictionary = shells[i]
		var rect: Rect2 = shell["rect"]
		var standing := 0.0
		for seg: PackedVector2Array in shell["node"].wall_segments():
			standing += seg[0].distance_to(seg[1])
		t.check((shell["node"].openings as Array).is_empty()
			and absf(standing - 2.0 * (rect.size.x + rect.size.y)) <= 1.0,
			"shell %d is not closed" % i)
		t.check(shell["node"].global_position.is_equal_approx(rect.position),
			"shell %d's wall is off its rect" % i)
	var extent := WorldGen.district_bounds(district)
	for record: Dictionary in DistrictReads.get_checkpoints(district):
		var origin: Vector2 = (record["frame"] as Transform2D).origin
		t.check(extent.grow(0.5).has_point(origin) and not extent.grow(-0.5).has_point(origin),
			"place %d: its origin %s is not on the district's edge %s"
				% [record["place"], origin, extent])
	district.queue_free()
	await t.frames(2)
