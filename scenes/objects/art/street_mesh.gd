extends RefCounted
## Objects domain, the 3D mesh of a piece of the street (`structure_meshes.gd`,
## `domain-art/meshes.md`; registered under the floor key of the `street` art): the pavement a flat
## slab level with a room's floor and the road a slab `ObjectStreetMeshConfig.kerb` px lower, each
## wearing its street tile (the sidewalk's slab joints, the asphalt's grain: `StructureSkin.tile`,
## repeated from the piece's `tile_offset`), and over the slab, a plain child `Paint` mesh: a kerb
## band along the edges that face the road, the lane's dashes down the middle of the road, each
## junction's zebra bars and stop line, a parking lot's bay lines (what its `StreetMarks` laid
## as `bay`, and the slanted ones as `slant_paint`, strips the lot's `width` wide) and a loading
## zone's yellow lines (`zone`), laid flat. The wear, the lane glyphs and the zones' words lie on
## it as decals (`wear_mesh.gd`).
## The paint's colours are the street painters' own (`ObjectArtStreetConfig`,
## `ObjectArtCrossingConfig`, `ObjectArtBayConfig`). A floor is static, so the meshes are built
## once, in a frame whose origin is the piece's corner, shared by every piece of one size and
## marks, and cast no shadow.


## The node a `floor_node` (a `Floor` of art `street`: `size`, `art_opts.kind`, `marks`) is shown
## by.
static func build(floor_node: Node2D) -> Node3D:
	var size: Vector2 = floor_node.get("size")
	var opts: Dictionary = floor_node.get("art_opts")
	var marks: Dictionary = floor_node.get("marks")
	var sidewalk := String(opts.get("kind", "asphalt")) == "sidewalk"
	var colour := ObjectArtStreetConfig.sidewalk_color if sidewalk else (
		ObjectArtStreetConfig.asphalt_color
	)
	var slab_key := MeshCache.key("street_slab", size, Color.WHITE, {
		"sidewalk": sidewalk,
		"thickness": ObjectStructureMeshConfig.floor_thickness,
		"kerb": ObjectStreetMeshConfig.kerb,
	})
	var node := MeshNodes.instance(
		MeshCache.fetch(slab_key, func() -> Mesh: return _slab(size, sidewalk)),
		Color.WHITE,
		false,
	)
	StructureSkin.tile(node, floor_node)
	var street_marks := floor_node.find_child("StreetMarks", true, false)
	var bays := {}
	if street_marks != null:
		bays = {
			"lines": street_marks.call(&"laid", "bay"),
			"slants": street_marks.call(&"laid", "slant_paint"),
			"zones": street_marks.call(&"laid", "zone"),
		}
	var layer := _paint_layer(size, sidewalk, colour, marks, bays)
	if layer != null:
		node.add_child(layer)
	WearMesh.attach_street(node, floor_node)
	return node


## The `Paint` child laid over the slab (the kerb band, the lane, the junctions), or null when the
## piece has none: its mesh is shared by every piece of one size and marks.
static func _paint_layer(
	size: Vector2,
	sidewalk: bool,
	colour: Color,
	marks: Dictionary,
	bays: Dictionary,
) -> MeshInstance3D:
	var key_opts := _tuning()
	key_opts["sidewalk"] = sidewalk
	key_opts["lane"] = bool(marks.get("lane", false))
	key_opts["along_x"] = _runs_along_x(size, marks)
	key_opts["crossings"] = var_to_str(marks.get("crossings", []))
	key_opts["edges"] = var_to_str(marks.get("edges", []))
	key_opts["bays"] = var_to_str(bays.get("lines", []))
	key_opts["slants"] = var_to_str(bays.get("slants", []))
	key_opts["zones"] = var_to_str(bays.get("zones", []))
	key_opts["slant_width"] = _slant_width(marks)
	key_opts["worn_bays"] = bool(marks.get("bays", {}).get("worn", false))
	var paint: Mesh = MeshCache.fetch(
		MeshCache.key("street_paint", size, colour, key_opts),
		func() -> Mesh: return _paint(size, sidewalk, colour, marks, bays),
	)
	if paint.get_surface_count() == 0:
		return null
	var layer := MeshNodes.instance(paint, Color.WHITE, false)
	layer.name = "Paint"
	return layer


## Whether a piece `size` px with `marks` runs along x: the marks' `along_x`, else its longer side.
static func _runs_along_x(size: Vector2, marks: Dictionary) -> bool:
	return marks.get("along_x", size.x >= size.y)


## The hue of paint `paint` laid over `ground` at the paint's own opacity (the painters draw it
## translucent; a mesh face has none).
static func over(ground: Color, paint: Color, opacity: float) -> Color:
	return ground.lerp(Color(paint.r, paint.g, paint.b), opacity)


## Where the zebra bars and stop line of the junction arm at `side` (a unit vector from the road
## toward its end) of a road `size` px lie, `reach` deep, in the road's frame: the crossing
## painter's canonical layout (the junction at the bottom edge, the stop line across the left half
## at the top, a gap, the bars, a gap) turned to face `side`.
static func crossing_rects(size: Vector2, side: Vector2, reach: float) -> Array[Rect2]:
	var across := size.x if side.x == 0.0 else size.y
	var arm := _arm_rect(size, side, reach)
	var turn := side.angle() - Vector2.DOWN.angle()
	var centre := Vector2(across, reach) * 0.5
	var out: Array[Rect2] = []
	for rect in _canonical(across, reach):
		var a := arm.get_center() + (rect.position - centre).rotated(turn)
		var b := arm.get_center() + (rect.end - centre).rotated(turn)
		out.append(Rect2(a, Vector2.ZERO).expand(b))
	return out


## The stop line and the bars of a crossing arm `across` wide and `reach` deep, in the crossing
## painter's frame (`crossing_painter.gd`).
static func _canonical(across: float, reach: float) -> Array[Rect2]:
	var line := float(ObjectArtCrossingConfig.crossing_line_px)
	var gap := float(ObjectArtCrossingConfig.crossing_gap_px)
	var bar := float(ObjectArtCrossingConfig.crossing_bar_px)
	var step := float(ObjectArtCrossingConfig.crossing_step_px)
	var zone_height := maxf(1.0, reach - line - gap * 2.0)
	var out: Array[Rect2] = [Rect2(0.0, 0.0, across * 0.5, line)]
	var x := step * 0.5
	while x < across - step * 0.5:
		out.append(Rect2(x - bar * 0.5, line + gap, bar, zone_height))
		x += step
	return out


## The arm of the road whose end is at `side`, `reach` deep, over the road's whole width.
static func _arm_rect(size: Vector2, side: Vector2, reach: float) -> Rect2:
	match side:
		Vector2.DOWN:
			return Rect2(0.0, size.y - reach, size.x, reach)
		Vector2.UP:
			return Rect2(0.0, 0.0, size.x, reach)
		Vector2.RIGHT:
			return Rect2(size.x - reach, 0.0, reach, size.y)
	return Rect2(0.0, 0.0, reach, size.y)


## Every value the shape reads (and what the key adds from the piece's own marks), so a change of
## any is another mesh.
static func _tuning() -> Dictionary:
	return {
		"thickness": ObjectStructureMeshConfig.floor_thickness,
		"kerb": ObjectStreetMeshConfig.kerb,
		"lift": ObjectStreetMeshConfig.mark_lift,
		"dash": ObjectStreetMeshConfig.lane_dash,
		"gap": ObjectStreetMeshConfig.lane_gap,
		"width": ObjectStreetMeshConfig.lane_width,
		"start": ObjectStreetMeshConfig.lane_start,
		"clear": ObjectStreetMeshConfig.lane_end_clear,
		"band": ObjectStreetMeshConfig.curb_band,
		"line": ObjectStreetMeshConfig.curb_line,
		"lighten": ObjectStreetMeshConfig.curb_line_lighten,
		"curb": ObjectArtStreetConfig.curb_color.to_html(),
		"lane_paint": ObjectArtStreetConfig.lane_color.to_html(),
		"cross_paint": ObjectArtCrossingConfig.crossing_color.to_html(),
		"cross_opacity": ObjectArtCrossingConfig.crossing_opacity,
		"bay_paint": ObjectArtBayConfig.paint_color.to_html(),
		"zone_paint": ObjectArtBayConfig.zone_color.to_html(),
		"bay_opacity": ObjectArtBayConfig.paint_opacity,
		"worn_bay_opacity": ObjectArtBayConfig.worn_opacity,
		"slant_width": ObjectArtBayConfig.slant_width,
		"cross": [
			ObjectArtCrossingConfig.crossing_line_px, ObjectArtCrossingConfig.crossing_gap_px,
			ObjectArtCrossingConfig.crossing_bar_px, ObjectArtCrossingConfig.crossing_step_px,
		],
	}


## The piece's solid: the pavement level with the ground and deep enough that its edge shows the
## whole kerb over the road, or the road a kerb lower, a thin slab; white, for the tile to colour.
static func _slab(size: Vector2, sidewalk: bool) -> Mesh:
	var kit := MeshKit.new()
	var thickness := ObjectStructureMeshConfig.floor_thickness
	var rect := Rect2(Vector2.ZERO, size)
	if sidewalk:
		var depth := thickness + ObjectStreetMeshConfig.kerb
		kit.box(MeshKit.volume(rect, -depth, depth), Color.WHITE)
	else:
		var top := -ObjectStreetMeshConfig.kerb
		kit.box(MeshKit.volume(rect, top - thickness, thickness), Color.WHITE)
	return kit.build()


## The paint over the slab (empty when the piece has none): a pavement's kerb band, a road's lane,
## junctions, bay lines and loading zones' lines (`bays`: the `lines` and `zones` rects and the
## `slants` segments its `StreetMarks` laid).
static func _paint(
	size: Vector2,
	sidewalk: bool,
	colour: Color,
	marks: Dictionary,
	bays: Dictionary,
) -> Mesh:
	var kit := MeshKit.new()
	if sidewalk:
		_curb(kit, size, marks.get("edges", []))
		_zebras(kit, size, colour, marks, 0.0)
		return kit.build()
	var top := -ObjectStreetMeshConfig.kerb
	var arms := _zebras(kit, size, colour, marks, top)
	if marks.get("lane", false):
		var paint := over(
			colour, ObjectArtStreetConfig.lane_color, ObjectArtStreetConfig.lane_color.a
		)
		_lane(kit, size, _runs_along_x(size, marks), paint, arms)
	var worn: bool = marks.get("bays", {}).get("worn", false)
	var bay_paint := over(colour, ObjectArtBayConfig.paint_color,
			ObjectArtBayConfig.worn_opacity if worn else ObjectArtBayConfig.paint_opacity)
	for line: Rect2 in bays.get("lines", []):
		_flat(kit, line, top, bay_paint)
	for slant: PackedVector2Array in bays.get("slants", []):
		_slant(kit, slant, Rect2(Vector2.ZERO, size), _slant_width(marks), bay_paint)
	_zone_lines(kit, colour, bays.get("zones", []))
	return kit.build()


## The loading zones' `lines` laid yellow flat on the road, `colour` its ground.
static func _zone_lines(kit: MeshKit, colour: Color, lines: Array) -> void:
	var paint := over(colour, ObjectArtBayConfig.zone_color, ObjectArtBayConfig.paint_opacity)
	for line: Rect2 in lines:
		_flat(kit, line, -ObjectStreetMeshConfig.kerb, paint)


## The width of a lot's slanted lines: the lot's own (`marks.bays.width`), else the tuned one.
static func _slant_width(marks: Dictionary) -> float:
	return float(marks.get("bays", {}).get("width", ObjectArtBayConfig.slant_width))


## The slanted bay line `slant` (`[from, to]`, its centre line, what `StreetMarks` laid as
## `slant_paint`) laid flat on the road as a strip `width` wide, `colour`, cut to the piece
## (`bounds`).
static func _slant(
	kit: MeshKit, slant: PackedVector2Array, bounds: Rect2, width: float, colour: Color
) -> void:
	var along := (slant[1] - slant[0]).normalized()
	var across := along.orthogonal() * width * 0.5
	var strip := PackedVector2Array(
		[slant[0] - across, slant[1] - across, slant[1] + across, slant[0] + across]
	)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(strip, _corners(bounds)):
		kit.extrude(part, -ObjectStreetMeshConfig.kerb, ObjectStreetMeshConfig.mark_lift, colour)


## The four corners of `rect`.
static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## The zebra bars and stop line of each of `marks`' crossings laid on the surface at height `top`
## of a piece `size` px (a road, or a kerb extension a crossing runs over), `colour` its ground;
## returns the arms they lie in.
static func _zebras(
	kit: MeshKit,
	size: Vector2,
	colour: Color,
	marks: Dictionary,
	top: float,
) -> Array[Rect2]:
	var arms: Array[Rect2] = []
	var paint := over(
		colour, ObjectArtCrossingConfig.crossing_color, ObjectArtCrossingConfig.crossing_opacity
	)
	for entry: Dictionary in marks.get("crossings", []):
		var side: Vector2 = entry["side"]
		var reach: float = entry["reach"]
		arms.append(_arm_rect(size, side, reach))
		for mark in crossing_rects(size, side, reach):
			_flat(kit, mark, top, paint)
	return arms


## The lane's dashes down the middle of a road `size` px, along x or y (`along_x`), `paint`
## coloured, none over a junction arm in `arms`.
static func _lane(
	kit: MeshKit,
	size: Vector2,
	along_x: bool,
	paint: Color,
	arms: Array[Rect2],
) -> void:
	var top := -ObjectStreetMeshConfig.kerb
	var length := size.x if along_x else size.y
	var middle := (size.y if along_x else size.x) * 0.5
	var width := ObjectStreetMeshConfig.lane_width
	var at := ObjectStreetMeshConfig.lane_start
	while at < length - ObjectStreetMeshConfig.lane_end_clear:
		var dash := ObjectStreetMeshConfig.lane_dash
		var rect := (
			Rect2(at, middle - width * 0.5, dash, width)
			if along_x
			else Rect2(middle - width * 0.5, at, width, dash)
		)
		var clear := true
		for arm in arms:
			clear = clear and not arm.intersects(rect)
		if clear:
			_flat(kit, rect, top, paint)
		at += dash + ObjectStreetMeshConfig.lane_gap


## The kerb on the pavement's `edges` (the sides, as unit vectors, facing the road): a dark band
## along the edge and a lighter line inside it.
static func _curb(kit: MeshKit, size: Vector2, edges: Array) -> void:
	var curb := ObjectArtStreetConfig.curb_color
	var band := ObjectStreetMeshConfig.curb_band
	var line := ObjectStreetMeshConfig.curb_line
	for side: Vector2 in edges:
		_flat(kit, _edge_band(size, side, 0.0, band), 0.0, curb)
		_flat(
			kit,
			_edge_band(size, side, band, line),
			0.0,
			curb.lightened(ObjectStreetMeshConfig.curb_line_lighten),
		)


## The band `width` px wide, `inset` px in from the `side` edge of a piece `size` px, along it.
static func _edge_band(size: Vector2, side: Vector2, inset: float, width: float) -> Rect2:
	match side:
		Vector2.UP:
			return Rect2(0.0, inset, size.x, width)
		Vector2.DOWN:
			return Rect2(0.0, size.y - inset - width, size.x, width)
		Vector2.LEFT:
			return Rect2(inset, 0.0, width, size.y)
	return Rect2(size.x - inset - width, 0.0, width, size.y)


## `rect` laid flat on the surface at height `top`, `colour` all over.
static func _flat(kit: MeshKit, rect: Rect2, top: float, colour: Color) -> void:
	kit.box(MeshKit.volume(rect, top, ObjectStreetMeshConfig.mark_lift), colour)
