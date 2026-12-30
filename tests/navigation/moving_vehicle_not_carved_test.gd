extends GameTest
## Issue #346 rule 6: a moving vehicle, however slow, is no hole, and whoever rides it leaves no
## hole of their own: a car with a driver and a passenger, at a crawl and at speed, has floor under
## it in the planning and the steering map.

const Floor := preload("res://tests/_navigation/vehicle_floor_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const CAR_AT := Vector2(300, 400)
## A crawl (px/s), well over standing still.
const CRAWL := 12.0
const FAST := 300.0
## How long (s) after it sets off the hole is gone: the next update of the planning map.
const GONE_BY := 3.0


func describe() -> Dictionary:
	return {
		"name": "A moving vehicle is no hole in the nav map",
		"description": "A car with two aboard crawls, then drives fast: neither it nor its riders "
			+ "are carved.",
		"tags": ["navigation", "vehicle", "bake", "rebake"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 4000, 800))
	s.switch(&"nav.rebake", true)
	s.vehicle(&"car", &"car", CAR_AT)
	s.actor(&"driver", &"puppet", Vector2(150, 100))
	s.actor(&"mate", &"puppet", Vector2(150, 150))


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	await t.seconds(0.3)
	if not t.require(
		await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the driver boards",
	):
		return
	if not t.require(
		await VehicleRide.board_by(t, &"mate", car, &"rear_left"), "the passenger boards",
	):
		return
	await t.seconds(1.0)
	await _drive(t, car, CRAWL, 8.0, "crawling")
	await _drive(t, car, FAST, 7.0, "driving fast")


## Hold `speed` for `seconds`; once the hole has had time to go, both maps have floor under the car
## all the way.
func _drive(
	t: TestContext, car: Node2D, speed: float, seconds: float, how: String,
) -> void:
	var p := t.puppet(&"driver")
	var started := t.time
	var carved_frames := 0
	var samples := 0
	var listed := 0
	var holes := 0
	while t.time < started + seconds:
		p.drive(1.0 if car.speed() < speed else 0.0, 0.0, false)
		await t.frames(1)
		t.trace("speed", car.speed())
		if t.time < started + GONE_BY:
			continue
		samples += 1
		if not Floor.open(t, car.global_position):
			carved_frames += 1
		listed = maxi(listed, t.world.match_handle.nav.stopped_vehicles()["outlines"].size())
		holes = maxi(holes, NavBuilder.character_holes(t.world).size())
	p.drive(0.0, 0.0, false)
	t.require(car.speed() > speed * 0.5, "premise: %s, the car is under way" % how)
	t.check(samples > 60, "%s: sampled" % how)
	t.expect_eq(carved_frames, 0, "%s: frames with no floor under the car" % how)
	t.expect_eq(listed, 0, "%s: it is never listed as stopped" % how)
	t.expect_eq(holes, 0, "%s: its riders leave no hole" % how)
