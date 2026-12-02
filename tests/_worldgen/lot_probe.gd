extends RefCounted
## Shared reads of the parking lot tests (not a test itself):
## `const Lots := preload("res://tests/_worldgen/lot_probe.gd")`. The numbers are the spec's own.

const District := preload("res://tests/_worldgen/district_probe.gd")
## The sidewalk's depth round a block (px).
const SIDEWALK := 80.0


## Whether `a` and `b` overlap by more than a rounding's width.
static func meet(a: Rect2, b: Rect2) -> bool:
	return a.grow(-0.5).intersects(b.grow(-0.5))


## The lots' bays among `bays` (`DistrictReads.get_bays`, which also holds the roads' curb bays,
## `kind` "curb", `docs/parking.md` P13): a lot's rules read these.
static func lot_bays(bays: Array) -> Array:
	return bays.filter(func(bay: Dictionary) -> bool: return bay["kind"] == "lot")


## The lot bays of `bays` (`DistrictReads.get_bays`) on `block`: a road's curb bay beside the block
## is not its lot's.
static func bays_of(bays: Array, block: int) -> Array:
	return lot_bays(bays).filter(func(bay: Dictionary) -> bool: return bay["block"] == block)


## The pavement of block `block`: the bounds of every street piece of that block.
static func pavement(streets: Array, block: int) -> Rect2:
	var out := Rect2()
	for piece: Dictionary in streets:
		if piece["block"] == block:
			out = piece["rect"] if out == Rect2() else out.merge(piece["rect"])
	return out


## The district of `district_seed` built under `parent` with lots off, and with the curbside
## parking `curbs` says (a lot's rules compare a district with its lots against one without them,
## and parking is laid round a lot's driveways, so that comparison is made without it).
static func without_lots(
	district_seed: int,
	force_plan: String,
	parent: Node,
	curbs := true,
) -> Node2D:
	return built(district_seed, force_plan, parent, false, curbs)


## The district of `district_seed` built under `parent` with its lots on or off (`lots`) and its
## curbside parking on or off (`curbs`), the switches put back.
static func built(
	district_seed: int,
	force_plan: String,
	parent: Node,
	lots: bool,
	curbs: bool,
) -> Node2D:
	var lots_were := WorldGenLotConfig.enabled
	var curbs_were := WorldGenCurbConfig.enabled
	WorldGenLotConfig.enabled = lots
	WorldGenCurbConfig.enabled = curbs
	var district := WorldGen.generate_district(
		district_seed,
		force_plan,
		District.ENTRANCE,
		parent,
	)
	WorldGenLotConfig.enabled = lots_were
	WorldGenCurbConfig.enabled = curbs_were
	return district


## What `root` holds, node by node, in each node's own frame: its path of names (a node the engine
## named itself by its class), its place, turn and scale. A tower's digest wherever it stands.
static func local_digest(root: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	_local(root, "", lines)
	return lines


static func _local(node: Node, path: String, lines: PackedStringArray) -> void:
	for child in node.get_children():
		var named := String(child.name)
		var here := "%s/%s" % [path, child.get_class() if named.begins_with("@") else named]
		if child is Node2D:
			var item := child as Node2D
			lines.append("%s|%s|%.4f|%s" % [
				here,
				item.position.snappedf(0.5),
				item.rotation,
				item.scale,
			])
		_local(child, here, lines)


## The clutter of `block` of `district`: `{ "<key> <place in its pavement>": world position }`.
static func clutter_in(district: Node2D, walk: Rect2, block: int) -> Dictionary:
	var out := {}
	for piece: Dictionary in WorldGen.get_clutter(district):
		if piece["block"] == block:
			var at := (piece["node"] as Node2D).global_position
			out["%s %s" % [piece["key"], (at - walk.position).round()]] = at
	return out


## The street lamps standing in `walk`: `{ "<place in it>": world position }`.
static func lamps_in(district: Node2D, walk: Rect2) -> Dictionary:
	var out := {}
	for lamp: Dictionary in WorldGen.get_streetlights(district):
		if walk.has_point(lamp["pos"]):
			out[str(((lamp["pos"] as Vector2) - walk.position).round())] = lamp["pos"]
	return out


## Whether a front or exit doorway of a tower of `district` other than `block`'s keeps `at` clear:
## the strip 400 px straight out of it, or 140 px of it, either with a lamp's reach (60 px).
static func other_door_keeps(district: Node2D, block: int, at: Vector2) -> bool:
	for tower: Dictionary in DistrictReads.get_towers(district):
		if tower["block"] == block:
			continue
		for door: Dictionary in WorldGen.get_openings(tower["node"]):
			if not (door["front"] or door["exit"]):
				continue
			var p: Vector2 = door["pos"]
			var out: Vector2 = door["outward"][0]
			var half := Vector2(out.y, out.x).abs() * (float(door["width"]) * 0.5 + 32.0)
			var strip := Rect2(p - half, Vector2.ZERO).expand(p + half + out * 400.0)
			if strip.grow(60.0).has_point(at) or p.distance_to(at) < 200.0:
				return true
	return false


## The bounds on the ground of a piece (a node with a `size`), however it is turned.
static func footprint(node: Node2D) -> Rect2:
	var size: Vector2 = node.get("size")
	return node.global_transform * Rect2(-size * 0.5, size)


## How wide `rect` is across a way along `way` (a unit axis direction).
static func across(rect: Rect2, way: Vector2) -> float:
	return rect.size.x if way.x == 0.0 else rect.size.y


## How deep `rect` is along `way`.
static func along(rect: Rect2, way: Vector2) -> float:
	return rect.size.y if way.x == 0.0 else rect.size.x
