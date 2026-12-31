extends GameTest
## Issue #346 rules 2 and 5: defenders, invaders, civilians and a human invader start clear of the
## vehicles, and a match with vehicles draws the same guns, looks and, for everyone no vehicle is in
## the way of, the very spots of one without. A car parked properly in a bay is hardly ever near
## enough a spawn to matter, so cars are also parked by hand, between the stage and the populate,
## right where the match without them put a defender, an invader, some civilians and the human.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const CAR := preload("res://scenes/vehicle/car.tscn")
const HUMAN := preload("res://scenes/character/character_base.tscn")
const Spawner := preload("res://scenes/match_spawner.gd")
const SEED := 7
## Seeds with every bay filled: the second parks two cars with a neighbour against the driver's
## door.
const FULL_SEEDS := [SEED, 42]
## A character's body radius (px): nearer a vehicle than this it overlaps it.
const BODY := 14.0
## Which fighters (the first defender and the first invader, of three and four) and which civilians,
## by spawn order, have a car parked on their spot.
const FIGHTERS_COVERED := [0, 3]
const COVERED := [0, 7, 19]
## A spot farther than this (px) from every hand-parked car has no vehicle in its way: the clearance
## a spawn keeps (20) off the car's carved outline (6 px out).
const CLEAR := 27.0
## How far (px), along each axis, off a spot a hand-parked car's corner is put: in that spot's way
## and no team mate's, who stand 40 px off.
const CORNER := 1.0
## Spots this near (px) are the same spot.
const SAME := 1.0
## More than any district has bays.
const ALL := 10_000
## A path (px) ending this near a point reaches it.
const ON_FOOT := 30.0


func describe() -> Dictionary:
	return {
		"name": "Everyone starts clear of the parked vehicles",
		"description": "Cars parked on the spots fighters, civilians and a human invader would "
			+ "take: they move, clear of them, and nobody else does. A district full of parked "
			+ "vehicles has nobody against one or walled in.",
		"tags": ["setup", "match", "vehicle", "parking", "spawn", "civilian", "district"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()


func run(t: TestContext) -> void:
	await _check_parked_on_their_spots(t)
	await _check_human_start(t)
	await _check_start_blocked_twice(t)
	for seed_value: int in FULL_SEEDS:
		await _check_full_bays(t, seed_value)


func _spec(vehicles: int) -> Dictionary:
	return MatchBuilder.spec({
		"seed": SEED, "vehicles": vehicles, "civilians": 60,
		"defenders": { "count": 3 }, "invaders": { "count": 4 },
	})


## A world of its own to stage a match in.
func _world(t: TestContext) -> Node2D:
	var world := Node2D.new()
	MainProbe.viewport(t).add_child(world)
	return world


func _free(t: TestContext, world: Node2D) -> void:
	world.get_parent().queue_free()
	await t.frames(3)


func _spots(characters: Array) -> Array:
	return characters.map(func(c: Node2D) -> Vector2: return c.global_position)


func _drawn(characters: Array) -> Array:
	return characters.map(
		func(c: Node) -> Array:
			return [c.inventory.item_name(), c.wardrobe.style, c.wardrobe.look_seed],
	)


## Those of `characters` standing against (or in) one of `vehicles`.
func _against(characters: Array, vehicles: Array) -> Array:
	return characters.filter(
		func(c: Node2D) -> bool:
			return vehicles.any(
				func(v: Node2D) -> bool: return Bays.gap(v, c.global_position) < BODY,
			),
	).map(func(c: Node) -> String: return String(c.name))


## The match without vehicles, or with a car parked by hand on each of `spots` (its corner just off
## it) before anyone is placed; `human`: it has a human invader, stepped out of the front door as
## Main's is.
func _match(t: TestContext, spots: Array, human: bool) -> MatchHandle:
	var world := _world(t)
	var spec := _spec(0)
	if human:
		var node := HUMAN.instantiate() as Node2D
		world.add_child(node)
		spec["human"] = { "node": node, "side": &"invader" }
		spec["front_step"] = MainRun.new().entrance_distance
	var handle: MatchHandle = await MatchBuilder.stage(spec, world)
	for spot: Vector2 in spots:
		var car := CAR.instantiate() as Node2D
		var half: Vector2 = VehicleConfig.kinds[&"car"]["size"] * 0.5
		car.position = world.to_local(spot - half - Vector2(CORNER, CORNER))
		world.add_child(car, true)
	await t.frames(3)
	return MatchBuilder.populate(handle, spec)


## What was drawn and where everyone stands.
func _snapshot(handle: MatchHandle) -> Dictionary:
	return {
		"fighters": _spots(handle.combatants),
		"walkers": _spots(handle.crowd.civilians),
		"guns": _drawn(handle.combatants),
		"looks": _drawn(handle.crowd.civilians),
	}


## Who has no car of `under` in the way of their spot in `was` and stands elsewhere in `now`, as
## `[index, was, now]`.
func _moved(was: Array, now: Array, cars: Array) -> Array:
	var out: Array = []
	for i in mini(was.size(), now.size()):
		var free := cars.all(func(v: Node2D) -> bool: return Bays.gap(v, was[i]) > CLEAR)
		if free and (now[i] as Vector2).distance_to(was[i]) > SAME:
			out.append([i, was[i], now[i]])
	return out


func _check_parked_on_their_spots(t: TestContext) -> void:
	var bare := await _match(t, [], false)
	var was := _snapshot(bare)
	await _free(t, bare.world)
	var under: Array = []
	for i: int in FIGHTERS_COVERED:
		under.append(was["fighters"][i])
	for i: int in COVERED:
		under.append(was["walkers"][i])
	var handle := await _match(t, under, false)
	var cars := handle.vehicles()
	if not t.require(cars.size() == under.size(), "premise: the cars are parked"):
		return
	t.check(
		under.all(func(p: Vector2) -> bool: return cars.any(func(v): return Bays.gap(v, p) < BODY)),
		"premise: a car is in the way of each of those spots",
	)
	t.expect_eq(_against(handle.combatants + handle.crowd.civilians, cars), [],
			"nobody starts against a car parked where they would have stood")
	t.check(_drawn(handle.combatants) == was["guns"], "the same guns and styles")
	t.check(_drawn(handle.crowd.civilians) == was["looks"], "the same civilians, dressed alike")
	t.expect_eq(_moved(was["fighters"], _spots(handle.combatants), cars), [],
			"fighters with no car in the way start where they did")
	t.expect_eq(_moved(was["walkers"], _spots(handle.crowd.civilians), cars), [],
			"and so do the civilians")
	await _free(t, handle.world)


## The human invader is combatant the last; a car on its start moves it alone.
func _check_human_start(t: TestContext) -> void:
	var bare := await _match(t, [], true)
	var was := _snapshot(bare)
	await _free(t, bare.world)
	var start: Vector2 = was["fighters"].back()
	var handle := await _match(t, [start], true)
	var cars := handle.vehicles()
	t.expect_eq(_against(handle.combatants + handle.crowd.civilians, cars), [],
			"a car at the human invader's start by the front door: nobody stands against it")
	t.expect_eq(_moved(was["fighters"], _spots(handle.combatants), cars), [],
			"and its team starts where it did")
	await _free(t, handle.world)


## A start that furniture blocks as well as a car is left too: nobody starts inside a vehicle.
func _check_start_blocked_twice(t: TestContext) -> void:
	var world := _world(t)
	var handle: MatchHandle = await MatchBuilder.stage(_spec(0), world)
	var at := _outermost_piece(handle)
	var car := CAR.instantiate() as Node2D
	car.position = world.to_local(at)
	world.add_child(car, true)
	await t.frames(2)
	var spawner := Spawner.new()
	spawner.handle = handle
	if not t.require(Bays.gap(car, at) < BODY and not spawner.is_clear(at, [], false),
			"premise: a piece and a car both block the start"):
		return
	var to: Vector2 = spawner.out_of_vehicles(at, handle.rooms)
	t.check(spawner.is_clear(to, []), "such a start moves to a spot clear of both (%s)" % to)
	await _free(t, world)


## The middle of the piece of furniture nearest the outside of the house.
func _outermost_piece(handle: MatchHandle) -> Vector2:
	var bounds := WorldGen.bounds(handle.rooms)
	var best := Vector2.INF
	var least := INF
	for hole: PackedVector2Array in NavBuilder.furniture_holes(handle.house):
		var middle := Vector2.ZERO
		for p in hole:
			middle += p / hole.size()
		var deep := minf(
			minf(middle.x - bounds.position.x, bounds.end.x - middle.x),
			minf(middle.y - bounds.position.y, bounds.end.y - middle.y),
		)
		if deep < least:
			least = deep
			best = middle
	return best


func _check_full_bays(t: TestContext, seed_value: int) -> void:
	var world := _world(t)
	var spec := _spec(ALL)
	spec["seed"] = seed_value
	var handle: MatchHandle = await MatchBuilder.build(spec, world)
	var vehicles := handle.vehicles()
	if not t.require(vehicles.size() > 20, "premise: the bays are full (%d)" % vehicles.size()):
		return
	var parked := _spots(vehicles)
	t.expect_eq(_overlapping(vehicles), [], "seed %d: no two vehicles overlap" % seed_value)
	await t.frames(90)
	t.expect_eq(_shoved(vehicles, parked), [], "and none is shoved out of its place")
	t.expect_eq(_against(handle.combatants + handle.crowd.civilians, vehicles), [],
			"nobody starts against a vehicle in its bay")
	t.expect_eq(_cut_off(handle), [], "nor is anybody walled in by them")
	t.expect_eq(_shut_out(handle), [],
			"each has a front door that opens, with a way on foot to it from the street")
	await _free(t, world)


## The pairs of `vehicles` whose bodies overlap.
func _overlapping(vehicles: Array) -> Array:
	var out: Array = []
	for i in vehicles.size():
		for k in range(i + 1, vehicles.size()):
			var over := Geometry2D.intersect_polygons(
				Bays.hull(vehicles[i]), Bays.hull(vehicles[k]),
			)
			if not over.is_empty():
				out.append([String(vehicles[i].name), String(vehicles[k].name)])
	return out


## Those of `vehicles` no longer where they stood (`parked`).
func _shoved(vehicles: Array, parked: Array) -> Array:
	var out: Array = []
	for i in vehicles.size():
		if (vehicles[i] as Node2D).global_position.distance_to(parked[i]) > SAME:
			out.append(String(vehicles[i].name))
	return out


## Those of the match with no way on foot to the street out of the front door.
func _cut_off(handle: MatchHandle) -> Array:
	var street := _street(handle)
	return (handle.combatants + handle.crowd.civilians).filter(
		func(c: Node2D) -> bool: return not _walks(handle, c.global_position, street),
	).map(func(c: Node) -> String: return String(c.name))


## The match's vehicles with neither front door both free to open and reached on foot from the
## street.
func _shut_out(handle: MatchHandle) -> Array:
	var street := _street(handle)
	var rider: Node = handle.combatants[0]
	return handle.vehicles().filter(
		func(v: Node2D) -> bool:
			return not [&"front_left", &"front_right"].any(
				func(id: StringName) -> bool:
					var stand: Vector2 = v.to_global(v.cabin.door(id).stand_point(BODY))
					return v.can_board(rider, id) and _walks(handle, street, stand),
			),
	).map(func(v: Node) -> String: return String(v.name))


## Whether the match's planning map has a way on foot from `from` to `to`.
func _walks(handle: MatchHandle, from: Vector2, to: Vector2) -> bool:
	var path := NavigationServer2D.map_get_path(NavWorld.map_of(handle.world), from, to, true)
	return (not path.is_empty() and path[0].distance_to(from) <= ON_FOOT
			and path[path.size() - 1].distance_to(to) <= ON_FOOT)


## A point out in front of the front entrance.
func _street(handle: MatchHandle) -> Vector2:
	var door: Dictionary = Spawner.front_door(
		Spawner.front_opening(handle.doorways.openings()), handle.rooms,
	)
	return (door["pos"] as Vector2) + (door["out"] as Vector2) * MainRun.new().entrance_distance
