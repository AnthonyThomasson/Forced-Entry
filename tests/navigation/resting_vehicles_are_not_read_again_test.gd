extends GameTest
## Issue #346: `NavWorld.stopped_vehicles()`, asked every frame by every civilian, reads no
## vehicle's outline again while all of them rest (`NavVehicles.reads` counts the reads), and still
## sees every change: one placed elsewhere while nobody asked, a push, a drive-off, one added and
## one freed.

const Floor := preload("res://tests/_navigation/vehicle_floor_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const CarScene := preload("res://scenes/vehicle/car.tscn")
const CAR_AT := Vector2(400, 300)
const VAN_AT := Vector2(900, 300)
const CAR_PLACED := Vector2(400, 650)
const ADDED_AT := Vector2(1800, 300)
## Frames asked in a row while nothing moves.
const ASKS := 120
## A shove, px/s of the car's speed.
const SHOVE := 100.0


func describe() -> Dictionary:
	return {
		"name": "Resting vehicles are not read again",
		"description": "The stopped vehicles are told without reading an outline while all rest; "
			+ "a teleport, a push, a drive-off, an add and a free are each seen.",
		"tags": ["navigation", "vehicle"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2400, 800))
	s.vehicle(&"car", &"car", CAR_AT)
	s.vehicle(&"van", &"van", VAN_AT, PI / 2.0)
	s.actor(&"driver", &"puppet", Vector2(150, 100))


func run(t: TestContext) -> void:
	await _kept_while_resting(t)
	await _placed_unasked(t)
	await _pushed(t)
	await _added_and_freed(t)
	await _driven_off(t)


## Ask once a frame until `count` are listed and every vehicle rests.
func _settle(t: TestContext, count: int) -> bool:
	var settled := func() -> bool:
		var vehicles := t.world.get_tree().get_nodes_in_group(&"vehicles")
		return (_outlines(t).size() == count
				and vehicles.all(func(v: Node) -> bool: return not v.is_physics_processing()))
	return await t.until(settled, 8.0)


func _outlines(t: TestContext) -> Array:
	return t.world.match_handle.nav.stopped_vehicles()["outlines"]


func _version(t: TestContext) -> int:
	return t.world.match_handle.nav.stopped_vehicles()["version"]


func _listed(t: TestContext, at: Vector2) -> bool:
	return _outlines(t).any(
		func(o: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, o)
	)


func _kept_while_resting(t: TestContext) -> void:
	if not t.require(await _settle(t, 2), "premise: both stand at rest and are listed"):
		return
	await t.frames(2)
	var version := _version(t)
	var reads := NavVehicles.reads
	for i in ASKS:
		await t.frames(1)
		_outlines(t)
	t.expect_eq(NavVehicles.reads - reads, 0, "outline reads over %d asks, all at rest" % ASKS)
	t.expect_eq(_version(t), version, "and the version stands")
	t.check(_listed(t, CAR_AT) and _listed(t, VAN_AT), "both are still listed where they stand")


## The car is set down elsewhere and comes to rest there while nobody asks.
func _placed_unasked(t: TestContext) -> void:
	var version := _version(t)
	var car := t.vehicle(&"car") as Node2D
	car.global_position = CAR_PLACED
	await t.seconds(4.0)
	t.require(not car.is_physics_processing(), "premise: it rests again")
	t.check(_listed(t, CAR_PLACED), "listed where it was placed")
	t.check(not _listed(t, CAR_AT), "and not where it stood")
	t.check(_version(t) != version, "the version changed")


func _pushed(t: TestContext) -> void:
	if not t.require(await _settle(t, 2), "premise: at rest before the push"):
		return
	var car := t.vehicle(&"car") as Node2D
	var from := car.global_position
	var version := _version(t)
	Knockback.push(car, Vector2(car.get_mass() * SHOVE, 0.0))
	await t.frames(3)
	t.check(_outlines(t).size() == 1, "a shoved car is not listed while it rolls")
	t.check(_version(t) != version, "the version changed")
	if not t.require(await _settle(t, 2), "it stands again and is listed"):
		return
	t.require(car.global_position.distance_to(from) > 20.0, "premise: the shove moved it")
	t.check(_listed(t, car.global_position), "listed where it came to rest")


func _added_and_freed(t: TestContext) -> void:
	var added := CarScene.instantiate() as Node2D
	added.position = ADDED_AT
	t.world.add_child(added)
	await t.frames(2)
	t.check(_listed(t, ADDED_AT), "one added is listed once its twin is built")
	t.require(await _settle(t, 3), "three stand")
	var version := _version(t)
	added.free()
	await t.frames(1)
	t.check(not _listed(t, ADDED_AT), "one freed is gone on the next frame")
	t.expect_eq(_outlines(t).size(), 2, "two are left")
	t.check(_version(t) != version, "the version changed")


func _driven_off(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
		await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the driver takes the wheel",
	):
		return
	await t.seconds(2.0)
	t.require(_outlines(t).size() == 2, "premise: seated with the engine on, it is still listed")
	var version := _version(t)
	t.puppet(&"driver").drive(1.0, 0.0, false)
	t.check(
		await t.until(func() -> bool: return _outlines(t).size() == 1, 3.0),
		"driven off, it is no longer listed",
	)
	t.puppet(&"driver").drive(0.0, 0.0, false)
	t.check(_version(t) != version, "the version changed")
