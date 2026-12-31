extends GameTest
## #345 meets #346 (docs/civilians.md CV17, CV19): a civilian who joins a match with vehicles
## stopped about does not appear in or against one, wherever it was left, and the vehicle moves
## only whom it displaces. Cars are stood mid-match on the very spots two joiners would have taken;
## in this pinned match the others start where, and dressed as, they would have without them.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Ride := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const CAR := preload("res://scenes/vehicle/car.tscn")
const SEED := 7
## Civilians of the match before anyone joins.
const STARTING := 6
const JOINERS := 4
## Which of the joiners, by the order they join in, have a car left on their spot.
const COVERED := [0, 2]
## A character's body radius (px): nearer a vehicle than this it overlaps it.
const BODY := 14.0
## Spots this near (px) are the same spot.
const SAME := 1.0
## How far (px), along each axis, off a spot a car's corner is put.
const CORNER := 1.0
## Where the cars stand before they are left on a spot.
const AWAY := Vector2(-20_000, 0)


func describe() -> Dictionary:
	return {
		"name": "A civilian joins clear of the vehicles left about",
		"description": "Cars left mid-match on the spots two joiners would take: they appear clear "
			+ "of them, and the others who join are where they would have been.",
		"tags": ["setup", "match", "vehicle", "civilian", "spawn", "district"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()


func run(t: TestContext) -> void:
	var bare := await _match(t)
	var was := _join_all(bare)
	if not t.require(was.size() == JOINERS, "premise: %d join with no car about" % JOINERS):
		return
	var spots := was.map(func(row: Dictionary) -> Vector2: return row["at"])
	await _free(t, bare.world)

	var handle := await _match(t)
	var cars: Array = []
	for i: int in COVERED:
		cars.append(await _leave_a_car(t, handle, cars.size(), spots[i]))
	if not t.require(
		handle.nav.stopped_vehicles()["outlines"].size() == COVERED.size(),
		"premise: the cars stand where they were left, stopped",
	):
		return
	var now := _join_all(handle)
	if not t.require(now.size() == JOINERS, "as many join among the cars (%d)" % now.size()):
		return
	for i in JOINERS:
		var at: Vector2 = now[i]["at"]
		for car: Node2D in cars:
			t.check(Bays.gap(car, at) >= BODY, "joiner %d is not against a car (%s)" % [i, at])
		if not COVERED.has(i):
			t.check(
				at.distance_to(spots[i]) < SAME,
				"joiner %d, no car in its way, is where it would be: %s for %s" % [i, at, spots[i]],
			)
		t.expect_eq(now[i]["look"], was[i]["look"], "joiner %d is dressed alike" % i)
		t.expect_eq(now[i]["name"], was[i]["name"], "joiner %d is numbered alike" % i)
	await _free(t, handle.world)


## A district match with `STARTING` civilians and no fighters, in a world of its own.
func _match(t: TestContext) -> MatchHandle:
	var world := Node2D.new()
	MainProbe.viewport(t).add_child(world)
	var handle: MatchHandle = await MatchBuilder.build(MatchBuilder.spec({
		"seed": SEED, "civilians": STARTING,
		"defenders": { "count": 0 }, "invaders": { "count": 0 },
	}), world)
	return handle


func _free(t: TestContext, world: Node2D) -> void:
	world.get_parent().queue_free()
	await t.frames(3)


## `{ at, look, name }` of each of `JOINERS` who join `handle`'s match one after another.
func _join_all(handle: MatchHandle) -> Array:
	var out: Array = []
	for i in JOINERS:
		var joiner: Node2D = handle.crowd.join()
		if joiner == null:
			break
		out.append({
			"at": joiner.global_position,
			"look": [joiner.wardrobe.style, joiner.wardrobe.look_seed],
			"name": String(joiner.name),
		})
	return out


## Car number `index` of `handle`'s match, stood out of the way and then left, mid-match, its
## corner just off `spot`.
func _leave_a_car(
	t: TestContext,
	handle: MatchHandle,
	index: int,
	spot: Vector2,
) -> Node2D:
	var car := CAR.instantiate() as Node2D
	car.position = handle.world.to_local(AWAY + Vector2(0, 1000 * index))
	handle.world.add_child(car, true)
	await t.frames(3)
	var half: Vector2 = VehicleConfig.kinds[&"car"]["size"] * 0.5
	await Ride.move_vehicle(t, car, spot - half - Vector2(CORNER, CORNER), 0.0)
	await t.frames(3)
	t.require(Bays.gap(car, spot) < BODY, "premise: a car stands on %s" % spot)
	return car
