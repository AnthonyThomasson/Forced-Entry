extends GameTest
## Issue #346 rule 6: a vehicle that has stood still for 1 s, driver or engine or not, one placed
## at rest at once, is a hole in the planning and the steering map, listed by
## `NavWorld.stopped_vehicles()`; when it moves off the hole goes at the next update. The first bake
## (`NavWorld.add`), the re-baker's ticks and `NavWorld.rebake_now` all carve it.

const Floor := preload("res://tests/_navigation/vehicle_floor_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const CAR_AT := Vector2(400, 300)
const VAN_AT := Vector2(900, 300)
## Where the car is moved before the forced re-bake and where the van is.
const CAR_LAST := Vector2(400, 600)
const VAN_LAST := Vector2(1400, 600)


func describe() -> Dictionary:
	return {
		"name": "A stopped vehicle is carved out of the nav map",
		"description": "A car and a van are holes in the planning and steering maps, with a driver "
			+ "and the engine running too; the car's hole goes when it drives off and comes back "
			+ "1 s after it stops.",
		"tags": ["navigation", "vehicle", "bake", "rebake"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2400, 800))
	s.switch(&"nav.rebake", true)
	s.vehicle(&"car", &"car", CAR_AT)
	s.vehicle(&"van", &"van", VAN_AT, PI / 2.0)
	s.actor(&"driver", &"puppet", Vector2(150, 100))


func run(t: TestContext) -> void:
	await _from_the_start(t)
	await _driven_off_and_stopped(t)
	await _forced(t)
	await _first_bake(t)


func _listed(t: TestContext, at: Vector2) -> bool:
	var outlines: Array = t.world.match_handle.nav.stopped_vehicles()["outlines"]
	return outlines.any(
		func(o: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, o)
	)


func _count(t: TestContext) -> int:
	return t.world.match_handle.nav.stopped_vehicles()["outlines"].size()


func _version(t: TestContext) -> int:
	return t.world.match_handle.nav.stopped_vehicles()["version"]


func _from_the_start(t: TestContext) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	t.check(
		await t.until(
			func(): return Floor.carved(t, CAR_AT) and Floor.carved(t, VAN_AT), 4.0,
		),
		"vehicles placed at rest are carved out of both maps",
	)
	t.expect_eq(_count(t), 2, "both are listed as stopped")
	t.check(_listed(t, CAR_AT) and _listed(t, VAN_AT), "each outline covers its vehicle")
	t.check(not nav.clear_of_furniture(CAR_AT, 0.0), "the car's ground is not clear")
	nav.show_holes(true)
	t.expect_eq(nav.overlay.vehicle_holes().size(), 2, "the overlay draws both holes")
	var version := _version(t)
	await t.seconds(2.0)
	t.expect_eq(_version(t), version, "nothing moved: the version stands")


func _driven_off_and_stopped(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
		await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the driver takes the wheel",
	):
		return
	await t.seconds(3.0)
	t.require(car.engine_state()["running"], "premise: the engine runs")
	t.check(Floor.carved(t, CAR_AT), "with a driver and the engine running it is still carved")
	t.expect_eq(_count(t), 2, "and still listed")

	var version := _version(t)
	var p := t.puppet(&"driver")
	p.drive(1.0, 0.0, false)
	await t.until(func(): return car.speed() > 150.0, 3.0)
	p.drive(0.0, 0.0, false)
	t.check(
		await t.until(func(): return Floor.open(t, CAR_AT), 3.0),
		"the hole goes once it has driven off",
	)
	t.expect_eq(_count(t), 1, "only the van is listed while the car is on its way")
	t.check(_version(t) != version, "the version changed")
	p.drive(0.0, 0.0, true)
	if not t.require(await t.until(func(): return car.speed() < 1.0, 8.0), "the car stops"):
		return
	await t.seconds(0.5)
	t.expect_eq(_count(t), 1, "stopped half a second, it is not listed yet")
	await t.seconds(0.7)
	t.expect_eq(_count(t), 2, "stopped over a second, it is")
	var there := car.global_position
	t.require(there.distance_to(CAR_AT) > 150.0, "premise: it stopped well away")
	t.check(await t.until(func(): return Floor.carved(t, there), 3.0), "carved where it stopped")
	t.check(await VehicleRide.exit(t, &"driver"), "the driver gets out")
	await t.seconds(2.5)
	t.check(Floor.carved(t, car.global_position), "left there, it stays carved")


func _forced(t: TestContext) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	var car := t.vehicle(&"car") as Node2D
	var van := t.vehicle(&"van") as Node2D
	nav.updater.timer.stop()  # only the forced re-bake runs
	await t.until(func() -> bool: return not nav.updater.busy(), 6.0)
	t.actor(&"driver").global_position = Vector2(150, 100)
	await VehicleRide.move_vehicle(t, car, CAR_LAST, 0.0)
	await VehicleRide.move_vehicle(t, van, VAN_LAST, 0.0)
	var told := [0]
	nav.rebake_now(func() -> void: told[0] += 1)
	if not t.require(await t.until(func(): return told[0] > 0, 8.0), "the forced re-bake lands"):
		return
	await t.frames(5)
	t.check(Floor.carved(t, CAR_LAST) and Floor.carved(t, VAN_LAST), "carved where they stand")
	t.check(Floor.open(t, VAN_AT), "and open where the van stood")


## A nav added over vehicles already at rest has them carved by its first bake, before any tick.
func _first_bake(t: TestContext) -> void:
	var old: NavWorld = t.world.match_handle.nav
	var of_site := {
		"root": old.site.house,
		"rooms": old.site.rooms,
	}
	old.free()
	await t.frames(3)
	var nav := NavWorld.add(t.world, of_site)
	t.world.match_handle.nav = nav
	if not t.require(await t.until(nav.settled, 6.0), "the new maps answer"):
		return
	t.check(Floor.carved(t, CAR_LAST) and Floor.carved(t, VAN_LAST), "the first bake carves them")
