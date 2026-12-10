extends GameTest
## The bay lines of a parking lot are painted on its asphalt (#295, interface 30): every floor of a
## lot's tiles lays, in its own frame, the part of the lot's `lines` (`DistrictReads.get_lots`)
## that lies on it, so over the lot's tiles the lines are laid whole when the paint is fresh; a
## worn lot's tiles lay broken pieces of them (and stain them with oil); no other floor lays a
## bay line. A lot is worn as one: its paint breaks up and its 1-3 oil stains lie the same whatever
## the cut of its tiles (the same seed built with tiles too big to cut it). An angled lot's slanted
## lines (`slants`, centre lines `line_width` wide) reach each of its floors whole, in the frame of
## `lines`, for Objects to lay the part of on the floor, and they are painted: over its floors the
## slants are laid whole (fresh) or broken (worn), each piece on one of the lot's slanted lines.
## Seed 30's district has lots of every position.

const District := preload("res://tests/_worldgen/district_probe.gd")
const SEED := 30
## A tile that no lot is cut by (px).
const UNCUT := 100_000.0
## A stain moved by a tile's edge lies within this of where the lot put it (px).
const STAIN_SLACK := 80.0


func describe() -> Dictionary:
	return {
		"name": "A lot's tiles paint its bay lines",
		"description": "Each lot floor lays the bay lines on it, fresh ones whole across the tile "
			+ "cuts, worn ones broken; floors that are no lot lay none.",
		"tags": ["worldgen", "district", "parking", "lot", "street", "objects"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()


## The bay rects (world space) a floor of `piece` lays.
func _laid(piece: Dictionary) -> Array[Rect2]:
	var node: Node2D = piece["node"]
	var marks := node.find_child("StreetMarks", true, false)
	var out: Array[Rect2] = []
	for rect: Rect2 in marks.laid("bay"):
		out.append(Rect2(node.global_position + rect.position, rect.size))
	return out


func _area(rects: Array) -> float:
	var total := 0.0
	for rect: Rect2 in rects:
		total += rect.get_area()
	return total


## Every rect of `laid` lies on one of `lines`.
func _on_lines(laid: Array[Rect2], lines: Array) -> bool:
	return laid.all(
		func(rect: Rect2) -> bool:
			return lines.any(func(line: Rect2) -> bool: return line.grow(0.01).encloses(rect)),
	)


func run(t: TestContext) -> void:
	await t.frames(3)
	var lots := DistrictReads.get_lots(t.world.district)
	var streets := DistrictReads.get_district_street(t.world.district)
	if not t.require(not lots.is_empty(), "premise: the district has lots"):
		return
	var worn := 0
	for lot: Dictionary in lots:
		var at := "the lot of block %d" % lot["block"]
		var lines: Array = lot["lines"]
		var tiles := streets.filter(
			func(piece: Dictionary) -> bool:
				return piece["kind"] == "lot" and piece["block"] == lot["block"]
		)
		var laid: Array[Rect2] = []
		for piece: Dictionary in tiles:
			var mine := _laid(piece)
			t.check(
				_on_lines(mine, [piece["rect"]]), "%s: a tile lays paint beyond itself" % at
			)
			laid.append_array(mine)
		t.check(_on_lines(laid, lines), "%s: paint lies off its lines" % at)
		var full := _area(lines)
		if lot["worn"]:
			worn += 1
			t.check(
				not laid.is_empty() and _area(laid) < full * 0.92,
				"%s: worn paint is broken (%.0f of %.0f px2)" % [at, _area(laid), full],
			)
		else:
			t.expect_near(_area(laid), full, 1.0, "%s: fresh lines are laid whole" % at)
	t.check(worn > 0 and worn < lots.size(), "premise: worn and fresh lots (%d worn)" % worn)
	_check_whole(t, lots, streets)
	_check_slants(t, lots, streets)
	_check_slants_painted(t, lots, streets)
	for piece: Dictionary in streets:
		# The roads' parking lanes and kerb extensions lay the curb bays' paint: `district_curbs`.
		if piece["kind"] != "lot" and not piece["role"] in ["curb_lane", "kerb"]:
			t.check(
				_laid(piece).is_empty(),
				"%s floor at %s lays a bay" % [piece["kind"], piece["rect"]],
			)


## Every floor of a lot is handed the lot's whole `slants` (none for a straight lot), in the frame
## of its `lines` (the district's before it is moved to its place: `origin` is the floor's corner
## there), and an angled lot is there to hand them.
func _check_slants(t: TestContext, lots: Array, streets: Array) -> void:
	var angled := 0
	for lot: Dictionary in lots:
		var at := "the lot of block %d (%s degrees)" % [lot["block"], lot["angle"]]
		var slants: Array = lot["slants"]
		angled += 1 if lot["angle"] != 90 else 0
		t.check((lot["angle"] == 90) == slants.is_empty(), "%s has %d slants" % [at, slants.size()])
		for piece: Dictionary in streets:
			if piece["kind"] != "lot" or piece["block"] != lot["block"]:
				continue
			_check_floor_slants(t, at, piece, slants)
	t.check(angled > 0, "premise: the district has an angled lot (%d)" % angled)


## The slanted segments (world space) a floor of `piece` lays as `kind` (`slant`).
func _laid_slants(piece: Dictionary) -> Array:
	var node: Node2D = piece["node"]
	var marks := node.find_child("StreetMarks", true, false)
	var out: Array = []
	for segment: PackedVector2Array in marks.laid("slant"):
		out.append([node.global_position + segment[0], node.global_position + segment[1]])
	return out


## Whether the segment `piece` (`[from, to]`) lies along one of the lot's `slants`.
func _on_a_slant(piece: Array, slants: Array) -> bool:
	return slants.any(func(slant: PackedVector2Array) -> bool: return _along_slant(piece, slant))


## Whether both ends of `piece` lie on the centre line `slant`.
func _along_slant(piece: Array, slant: PackedVector2Array) -> bool:
	var way := (slant[1] - slant[0]).normalized()
	for end: Vector2 in piece:
		var along := (end - slant[0]).dot(way)
		var off := absf((end - slant[0]).cross(way))
		if off > 0.5 or along < -0.5 or along > slant[0].distance_to(slant[1]) + 0.5:
			return false
	return true


## The length (px) of the segments `pieces` (`[from, to]` each).
func _length(pieces: Array) -> float:
	var total := 0.0
	for piece: Array in pieces:
		total += (piece[0] as Vector2).distance_to(piece[1])
	return total


## Over an angled lot's floors, its slanted lines are laid whole when fresh and broken when worn,
## each piece on a slant, and a lot floor of a straight lot lays none.
func _check_slants_painted(t: TestContext, lots: Array, streets: Array) -> void:
	var checked := 0
	for lot: Dictionary in lots:
		var at := "the lot of block %d (%s degrees)" % [lot["block"], lot["angle"]]
		var laid: Array = []
		for piece: Dictionary in streets:
			if piece["kind"] == "lot" and piece["block"] == lot["block"]:
				laid.append_array(_laid_slants(piece))
		if lot["angle"] == 90:
			t.check(laid.is_empty(), "%s lays %d slanted lines" % [at, laid.size()])
			continue
		checked += 1
		var segments: Array = (lot["slants"] as Array).map(
			func(slant: PackedVector2Array) -> Array: return [slant[0], slant[1]],
		)
		var full := _length(segments)
		t.check(
			laid.all(func(piece: Array) -> bool: return _on_a_slant(piece, lot["slants"])),
			"%s: slanted paint lies off its lines" % at,
		)
		if lot["worn"]:
			t.check(
				not laid.is_empty() and _length(laid) < full * 0.92,
				"%s: worn slants are broken (%.0f of %.0f px)" % [at, _length(laid), full],
			)
		else:
			t.expect_near(_length(laid), full, 1.0, "%s: fresh slants are laid whole" % at)
	t.check(checked > 0, "premise: the district has an angled lot (%d)" % checked)


## The floor `piece` of a lot holds `slants` (the lot's) in the frame of its own `marks`.
func _check_floor_slants(t: TestContext, at: String, piece: Dictionary, slants: Array) -> void:
	var bays: Dictionary = piece["node"].marks["bays"]
	var moved: Vector2 = (piece["rect"] as Rect2).position - bays["origin"]
	t.check(bays["slants"].size() == slants.size(), "%s: a floor's slants" % at)
	for i in mini(bays["slants"].size(), slants.size()):
		for end in 2:
			t.check(
				(bays["slants"][i][end] + moved).is_equal_approx(slants[i][end]),
				"%s: a floor's slant %d is elsewhere" % [at, i],
			)


## The bay rects of the lot tiles of `lot` in `streets` laid as `kind` (`bay`, `stain`), in
## lot-local px (from the lot's corner).
func _local(streets: Array, lot: Dictionary, kind: String) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for piece: Dictionary in streets:
		if piece["kind"] != "lot" or piece["block"] != lot["block"]:
			continue
		var node: Node2D = piece["node"]
		var marks := node.find_child("StreetMarks", true, false)
		for rect: Rect2 in marks.laid(kind):
			var at: Vector2 = node.global_position + rect.position - lot["rect"].position
			out.append(Rect2(at, rect.size))
	return out


## `{ line index: [[from, to], ...] }` the stretches of each of `lot`'s lines that are painted,
## touching pieces joined (a line cut by a tile's edge is one stretch where the paint runs on).
func _stretches(streets: Array, lot: Dictionary) -> Dictionary:
	var lines: Array = (lot["lines"] as Array).map(
		func(line: Rect2) -> Rect2: return Rect2(line.position - lot["rect"].position, line.size)
	)
	var runs := {}
	for rect in _local(streets, lot, "bay"):
		for i in lines.size():
			var line: Rect2 = lines[i]
			if line.grow(0.01).encloses(rect):
				var along := line.size.x >= line.size.y
				var from := rect.position.x if along else rect.position.y
				var to := rect.end.x if along else rect.end.y
				runs[i] = runs.get(i, []) + [[from, to]]
	for i: int in runs:
		var joined := []
		var sorted: Array = runs[i]
		sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for stretch: Array in sorted:
			if not joined.is_empty() and stretch[0] <= joined[-1][1] + 0.05:
				joined[-1][1] = maxf(joined[-1][1], stretch[1])
			else:
				joined.append(stretch.duplicate())
		runs[i] = joined
	return runs


## Whether the stretches `a` and `b` (`_stretches`) are the same to a hair.
func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.keys().size() != b.keys().size():
		return false
	for i: int in a:
		if not b.has(i) or a[i].size() != b[i].size():
			return false
		for k in a[i].size():
			if absf(a[i][k][0] - b[i][k][0]) > 0.05 or absf(a[i][k][1] - b[i][k][1]) > 0.05:
				return false
	return true


## The lots of seed `SEED` built with tiles too big to cut one, by block: `{ lot, streets }`.
func _uncut(t: TestContext) -> Dictionary:
	var since := StaticLedger.mark()
	StaticLedger.override(WorldGenDistrictConfig, &"tile_max", UNCUT)
	var parent := Node2D.new()
	t.world.add_child(parent)
	var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, parent)
	StaticLedger.put_back(since)
	var streets := DistrictReads.get_district_street(district)
	var out := {}
	for lot: Dictionary in DistrictReads.get_lots(district):
		out[lot["block"]] = { "lot": lot, "streets": streets }
	return out


## A lot's wear does not depend on how its floors are cut: the same stretches painted, the same
## 1-3 stains (at most a tile's edge away), none on a fresh lot.
func _check_whole(t: TestContext, lots: Array, streets: Array) -> void:
	var uncut := _uncut(t)
	var cut_lots := 0
	for lot: Dictionary in lots:
		var at := "the lot of block %d" % lot["block"]
		var whole: Dictionary = uncut[lot["block"]]
		var stains := _local(streets, lot, "stain")
		var once := _local(whole["streets"], whole["lot"], "stain")
		if not lot["worn"]:
			t.check(stains.is_empty(), "%s: a fresh lot is stained" % at)
			continue
		var tiles := streets.filter(
			func(piece: Dictionary) -> bool:
				return piece["kind"] == "lot" and piece["block"] == lot["block"]
		)
		cut_lots += 1 if tiles.size() > 1 else 0
		t.check(
			_same(_stretches(streets, lot), _stretches(whole["streets"], whole["lot"])),
			"%s: its paint breaks up differently when its floors are cut" % at,
		)
		t.check(
			stains.size() >= 1 and stains.size() <= 3 and stains.size() == once.size(),
			"%s: %d stains, %d on its whole floor (1-3 a lot)" % [at, stains.size(), once.size()],
		)
		for stain in stains:
			t.check(
				_near(once, stain),
				"%s: a stain at %s is not where its lot put one" % [at, stain.get_center()],
			)
	t.check(cut_lots > 0, "premise: a worn lot is cut into tiles")


## Whether some rect of `rects` has its centre within `STAIN_SLACK` of `rect`'s.
func _near(rects: Array[Rect2], rect: Rect2) -> bool:
	return rects.any(
		func(o: Rect2) -> bool: return o.get_center().distance_to(rect.get_center()) < STAIN_SLACK,
	)
