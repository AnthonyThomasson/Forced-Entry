class_name DistrictSpawner
## World Generation domain: builds a downtown district (`DistrictLayout` is its geometry): the
## street grid (DistrictStreets, with the parking lots of `DistrictLots` in it), a tower in every
## block, built as a house is (HouseSpawner: walls, doors, furniture, clutter, wear), and the ring
## of shells (DistrictShells). The centre tower is the house, placed so its front door lands on the
## entrance; the district hangs off one root Node2D that stays at the origin, so every position it
## reports is in world space.

const HOUSE_BLOCK := DistrictLayout.HOUSE_BLOCK


## Build the district of `district_seed` under `parent` and return its root. `force_plan` ("" for
## none) is the centre tower's plan, any house or tower plan. The root carries what was placed as
## metadata, read through WorldGen: `house`, `towers`
## (`{ block, plan, turn, node, rect, front, wall, podium, awning, sign }`), `rooms`
## (`WorldGen.district_rooms`), `streets` and `shells`, `walkways` (`DistrictWalkways.of`), and
## `lots`, `bays`, `lot_lamps`, `checkpoints` and `checkpoint_ground` (`DistrictReads`).
static func spawn(
	district_seed: int,
	force_plan: String,
	front_entrance_world: Vector2,
	parent: Node,
) -> Node2D:
	var layout := DistrictLayout.compute(district_seed, force_plan)
	var blocks: Array = layout["blocks"]
	var centre: Dictionary = blocks[HOUSE_BLOCK]
	var delta: Vector2 = front_entrance_world - ((centre["corner"] as Vector2) + centre["front"])
	var root := Node2D.new()
	root.name = "District"
	parent.add_child(root)
	var floors := DistrictStreets.build(layout, delta, root, district_seed)
	root.set_meta("streets", floors.filter(
		func(f: Dictionary) -> bool: return not f.has("place"),
	))
	root.set_meta("lots", _lots(layout, delta))  # Whole, until `_park` has finished them.
	var towers := _towers(blocks, delta, root)
	var lot_lamps := _street_furniture(layout, delta, root, towers, district_seed)
	root.set_meta("towers", towers)
	root.set_meta("house", towers[HOUSE_BLOCK]["node"])
	root.set_meta("rooms", _rooms(towers))
	root.set_meta("walkways", DistrictWalkways.build(layout, delta))
	_park(lot_lamps, _road_bays(layout, delta), root)
	root.set_meta("shells", DistrictShells.build(layout["shells"], delta, root, district_seed))
	_checkpoints(layout, delta, floors, root)
	return root


## Set the checkpoints of `layout`, shifted by `delta`, on `root` as `checkpoints` (their records),
## stand each one (`CheckpointFactory.spawn`) and close its tunnel with a building; set what stands
## on the ground of each, its floors of `floors` among them, as `checkpoint_ground`
## (`DistrictReads.get_checkpoint_ground`).
static func _checkpoints(layout: Dictionary, delta: Vector2, floors: Array, root: Node2D) -> void:
	var records: Array = []
	var ground: Array = []
	for i in layout["checkpoints"].size():
		var record := DistrictCheckpoints.shifted(
			layout["checkpoints"][i],
			delta,
			root.get_meta("walkways"),
		)
		var place: int = record["place"]
		var rect := DistrictLayout.shifted(layout["checkpoint_backs"][i], delta)
		var holder := Node2D.new()
		holder.name = "Checkpoint %d" % place
		root.add_child(holder)
		var building := BuildingWalls.new(holder, WorldGenShellConfig.wall, GeneralCatalog.WALL)
		var wall := building.add_room(rect, [], "Walls")
		building.add_floor(rect, GeneralCatalog.FLOORS["concrete"], "Floor")
		CheckpointFactory.spawn(record, holder)
		records.append(record)
		ground.append({
			"place": place,
			"floors": floors.filter(
				func(f: Dictionary) -> bool: return f.get("place", -1) == place,
			),
			"back": { "rect": rect, "node": wall },
		})
	root.set_meta("checkpoints", records)
	root.set_meta("checkpoint_ground", ground)


## Finish the lots `root` holds as `lots` (`_lots`): their lamps (`lot_lamps`) set, the fence of
## each fenced one stood (`LotFence`), and every one of their bays, then the `road_bays` (the parked
## sides'), set as `bays`.
static func _park(lot_lamps: Array, road_bays: Array, root: Node2D) -> void:
	var planned: Array = root.get_meta("lots")
	var lots: Array = []
	var bays: Array = []
	var fences: Node2D = null
	for lot: Dictionary in planned:
		bays.append_array(lot["bays"])
		lot.erase("bays")
		for run: Rect2 in lot["fence"]:
			if fences == null:
				fences = Node2D.new()
				fences.name = "Lot Fences"
				root.add_child(fences)
			LotFence.build(fences, run)
		lot["lamps"] = _posts_of(lot_lamps, lot["block"])
		lots.append(lot)
	root.set_meta("lots", lots)
	root.set_meta("bays", bays + road_bays)


## The curb bays of `layout` and then its loading zones, shifted by `delta`, as
## `DistrictReads.get_bays` lists them.
static func _road_bays(layout: Dictionary, delta: Vector2) -> Array:
	return (layout["bays"] + layout["zones"]).map(
		func(bay: Dictionary) -> Dictionary: return DistrictLots.shifted_bay(bay, delta),
	)


## The `{ pos, size }` of the posts of `lot_lamps` that stand in lot `block`.
static func _posts_of(lot_lamps: Array, block: int) -> Array:
	return lot_lamps.filter(
		func(lamp: Dictionary) -> bool: return lamp["block"] == block,
	).map(
		func(lamp: Dictionary) -> Dictionary: return { "pos": lamp["pos"], "size": lamp["size"] },
	)


## The lots of `layout`, shifted by `delta` (`DistrictLots.shifted`).
static func _lots(layout: Dictionary, delta: Vector2) -> Array:
	return layout["lots"].map(
		func(plan: Dictionary) -> Dictionary: return DistrictLots.shifted(plan, delta),
	)


## The lamp posts of the lit lots `lots` (`LotLamps`), under a `Lot Lamps` node of `root`: `[{ pos,
## node, size, block }]`, set as `lot_lamps`.
static func _lot_lamps(lots: Array, root: Node2D, district_seed: int) -> Array:
	var holder := Node2D.new()
	holder.name = "Lot Lamps"
	root.add_child(holder)
	var out: Array = []
	for lot: Dictionary in lots:
		out.append_array(LotLamps.build(holder, lot, district_seed))
	if out.is_empty():
		holder.free()
	return out


## The street lamps and the sidewalk clutter of the district, kept clear of the doorways of every
## tower, of the crossings, of the lots and of the curb bays and loading zones and their door bands:
## set as `streetlights` and `clutter` on `root`. The lamps of the lit lots stand before the
## clutter, whose posts they join; they are set as `lot_lamps` and returned.
static func _street_furniture(
	layout: Dictionary,
	delta: Vector2,
	root: Node2D,
	towers: Array,
	district_seed: int,
) -> Array:
	var pavements: Array = []
	var taken := DistrictKeepouts.new()
	for block: Dictionary in layout["blocks"]:
		pavements.append(
			DistrictLayout.shifted(block["area"], delta).grow(WorldGenDistrictConfig.sidewalk),
		)
	for tower: Dictionary in towers:
		taken.zones.append_array(StreetLamps.door_zones(
			WorldGen.get_rooms(tower["node"]),
			WorldGen.get_openings(tower["node"]),
		))
		taken.bodies.append((tower["rect"] as Rect2).grow(_body()))
	for landing: Rect2 in layout["landings"]:
		taken.landings.append(DistrictLayout.shifted(landing, delta))
	for bay: Dictionary in layout["bays"] + layout["zones"]:
		taken.bays.append(DistrictLayout.shifted(bay["rect"], delta))
	for band: Rect2 in layout["bay_bands"] + layout["zone_bands"]:
		taken.bays.append(DistrictLayout.shifted(band, delta))
	var lots: Array = root.get_meta("lots")
	for lot: Dictionary in lots:
		for key: String in ["rect", "driveway", "mouth"]:
			taken.lots.append(lot[key])
	var lamps := DistrictStreets.lamps(pavements, taken, root, district_seed)
	root.set_meta("streetlights", lamps)
	for lamp: Dictionary in lamps:
		var size: Vector2 = lamp["size"]
		taken.posts.append(Rect2((lamp["pos"] as Vector2) - size * 0.5, size))
	var lot_lamps := _lot_lamps(lots, root, district_seed)
	root.set_meta("lot_lamps", lot_lamps)
	for lamp: Dictionary in lot_lamps:
		var size: Vector2 = lamp["size"]
		taken.posts.append(Rect2((lamp["pos"] as Vector2) - size * 0.5, size))
	root.set_meta("clutter", DistrictStreets.clutter(pavements, taken, root, district_seed))
	return lot_lamps


## How far past a tower's rooms the street furniture keeps off it: the podium band and the margin.
static func _body() -> float:
	return WorldGenTowerConfig.podium_depth + WorldGenTowerConfig.margin


## A tower in every block of `blocks`, shifted by `delta`, under `root`, dressed (TowerDressing):
## the entries `DistrictReads.get_towers` describes. Each is built from an RNG of its own
## (`tower_seed`), so a seed's towers never shift.
static func _towers(blocks: Array, delta: Vector2, root: Node2D) -> Array:
	var towers: Array = []
	for block: Dictionary in blocks:
		var rng := RandomNumberGenerator.new()
		rng.seed = block["tower_seed"]  # Already `hash([seed, "tower", block])`: not hashed again.
		var door: Vector2 = (block["corner"] as Vector2) + block["front"] + delta
		var node := HouseSpawner.spawn(
			block["plan"],
			door,
			rng,
			root,
			{ "turn": block["turn"], "street": false },
		)
		node.name = "House" if block["block"] == HOUSE_BLOCK else "Tower%d" % block["block"]
		var tower := {
			"block": block["block"],
			"plan": block["plan"],
			"turn": block["turn"],
			"node": node,
			"wall": HouseSpawner.plan_of(block["plan"])["wall_thickness"],
			"rect": WorldGen.bounds(WorldGen.get_rooms(node)),
			"front": WorldGen.get_openings(node).filter(
				func(o: Dictionary) -> bool: return o["front"],
			)[0],
		}
		tower.merge(TowerDressing.dress(tower))
		towers.append(tower)
	return towers


## Every tower's rooms as `{ key, type, rect }`: the house's keys plain, a neighbour's keyed
## `<block>:<key>` so no two clash.
static func _rooms(towers: Array) -> Array:
	var rooms: Array = []
	for tower: Dictionary in towers:
		for room: Dictionary in WorldGen.get_rooms(tower["node"]):
			var keyed := room.duplicate()
			if tower["block"] != HOUSE_BLOCK:
				keyed["key"] = "%d:%s" % [tower["block"], room["key"]]
			rooms.append(keyed)
	return rooms
