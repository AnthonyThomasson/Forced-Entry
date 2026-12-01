extends GameTest
## The bay lines of a parking lot are painted on its asphalt (#295, interface 2): every floor of a
## lot's tiles lays, in its own frame, the part of the lot's `lines` (`DistrictReads.get_lots`)
## that lies on it, so over the lot's tiles the lines are laid whole when the paint is fresh; a
## worn lot's tiles lay broken pieces of them (and stain them with oil); no other floor lays a
## bay line. Seed 30's district has lots of every position.

const District := preload("res://tests/_worldgen/district_probe.gd")
const SEED := 30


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
	for piece: Dictionary in streets:
		if piece["kind"] != "lot":
			t.check(
				_laid(piece).is_empty(),
				"%s floor at %s lays a bay" % [piece["kind"], piece["rect"]],
			)
