extends GameTest
## Issue #346 rules 2 and 5: defenders, invaders and civilians start clear of the vehicles, and a
## match with vehicles draws the same guns, looks and, for whoever had no vehicle in the way, the
## same spots as one without. A car parked properly in a bay is hardly ever near enough a spawn to
## matter, so cars are also parked by hand, between the stage and the populate, right where the
## match without them put an invader and some civilians.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const CAR := preload("res://scenes/vehicle/car.tscn")
const Spawner := preload("res://scenes/match_spawner.gd")
const SEED := 7
## A character's body radius (px): nearer a vehicle than this it overlaps it.
const BODY := 14.0
## Which civilians (by spawn order) have a car parked on their spot.
const COVERED := [0, 7, 19]
## A civilian whose spot is this far (px) from every hand-parked car has no reason to move.
const WELL_CLEAR := 300.0
## More than any district has bays.
const ALL := 10_000


func describe() -> Dictionary:
	return {
		"name": "Everyone starts clear of the parked vehicles",
		"description": "Cars parked on the spots an invader and civilians would take: they start "
			+ "elsewhere, clear of them, and nothing else drawn shifts. A district full of parked "
			+ "vehicles has nobody against one, and none of them has been shoved.",
		"tags": ["setup", "match", "vehicle", "parking", "spawn", "civilian", "district"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()


func run(t: TestContext) -> void:
	await _check_parked_on_their_spots(t)
	await _check_full_bays(t)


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


## How far (px) `point` is from vehicle `v`'s outline, 0 inside it.
func _gap(point: Vector2, v: Node2D) -> float:
	var hull := Bays.hull(v)
	if Geometry2D.is_point_in_polygon(point, hull):
		return 0.0
	var best := INF
	for i in hull.size():
		var next: Vector2 = hull[(i + 1) % hull.size()]
		var near := Geometry2D.get_closest_point_to_segment(point, hull[i], next)
		best = minf(best, near.distance_to(point))
	return best


## Those of `characters` standing against (or in) one of `vehicles`.
func _against(characters: Array, vehicles: Array) -> Array:
	return characters.filter(
		func(c: Node2D) -> bool:
			return vehicles.any(
				func(v: Node2D) -> bool: return _gap(c.global_position, v) < BODY,
			),
	).map(func(c: Node) -> String: return String(c.name))


## Where Main starts an invading human: its run's distance out of the front entrance.
func _street_start(handle: MatchHandle) -> Vector2:
	var door: Dictionary = Spawner.front_door(
		Spawner.front_opening(handle.doorways.openings()), handle.rooms,
	)
	return (door["pos"] as Vector2) + (door["out"] as Vector2) * MainRun.new().entrance_distance


## What a match without vehicles drew and where it put everyone.
func _bare(t: TestContext) -> Dictionary:
	var world := _world(t)
	var handle: MatchHandle = await MatchBuilder.build(_spec(0), world)
	var out := {
		"fighters": _spots(handle.combatants),
		"walkers": _spots(handle.civilians),
		"guns": _drawn(handle.combatants),
		"looks": _drawn(handle.civilians),
	}
	await _free(t, world)
	return out


## The match again, with a car parked by hand on each of `spots` before anyone is placed.
func _parked_on(t: TestContext, spots: Array) -> MatchHandle:
	var world := _world(t)
	var handle: MatchHandle = await MatchBuilder.stage(_spec(0), world)
	for spot: Vector2 in spots:
		var car := CAR.instantiate() as Node2D
		car.position = world.to_local(spot)
		world.add_child(car, true)
	await t.frames(3)
	return MatchBuilder.populate(handle, _spec(0))


func _check_parked_on_their_spots(t: TestContext) -> void:
	var was := await _bare(t)
	# The first invader is the fourth combatant placed, after the three defenders.
	var under: Array = [was["fighters"][3]]
	for i: int in COVERED:
		under.append(was["walkers"][i])
	var handle := await _parked_on(t, under)
	var cars := handle.vehicles()
	if not t.require(cars.size() == under.size(), "premise: the cars are parked"):
		return
	t.expect_eq(_against(handle.combatants + handle.civilians, cars), [],
			"nobody starts against a car parked where they would have stood")
	t.check(_drawn(handle.combatants) == was["guns"], "the same guns and styles")
	t.check(_drawn(handle.civilians) == was["looks"], "the same civilians, dressed alike")
	t.expect_eq(_moved(was["walkers"], _spots(handle.civilians), under), [],
			"civilians with no car in the way start where they did")
	await _free(t, handle.world)


## The spots of `was` with no car of `under` near that are now elsewhere.
func _moved(was: Array, now: Array, under: Array) -> Array:
	var out: Array = []
	for i in mini(was.size(), now.size()):
		var far := under.all(
			func(p: Vector2) -> bool: return p.distance_to(was[i]) > WELL_CLEAR,
		)
		if far and (now[i] as Vector2).distance_to(was[i]) > 1.0:
			out.append([i, was[i], now[i]])
	return out


func _check_full_bays(t: TestContext) -> void:
	var world := _world(t)
	var handle: MatchHandle = await MatchBuilder.build(_spec(ALL), world)
	var vehicles := handle.vehicles()
	if not t.require(vehicles.size() > 20, "premise: the bays are full (%d)" % vehicles.size()):
		return
	var parked := _spots(vehicles)
	t.expect_eq(_against(handle.combatants + handle.civilians, vehicles), [],
			"nobody starts against a vehicle in its bay")
	t.check(
		vehicles.all(func(v: Node2D) -> bool: return _gap(_street_start(handle), v) >= BODY),
		"nor would a human invader, at its start out of the front door",
	)
	await t.seconds(1.5)
	t.check(_spots(vehicles) == parked, "and no vehicle has been shoved by anyone's spawn")
	await _free(t, world)
