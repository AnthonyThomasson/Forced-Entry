extends GameTest
## Issue #346 rule 9: in a district match with parked vehicles, the human player boards a parked car
## by Space and drives it out of its bay with its own keys. With someone at the wheel of another it
## can take a free passenger seat, but it never drives: not by its keys from that seat, not by the
## driver's door.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 7
const PARKED := 14
## No other vehicle's centre within this (px) of a car the test takes: its doors are the only ones
## in reach and nothing parked is in its way.
const ALONE := 330.0
## Room (px) the car needs, past its body, to drive out.
const ROOM := 200.0


func describe() -> Dictionary:
	return {
		"name": "The player drives a parked car out of its bay, never an occupied one",
		"description": "District match with parked vehicles: Space boards a free car into the "
			+ "driver's seat and S or W drives it out of its bay; in a car somebody drives, the "
			+ "player gets a passenger seat and its keys move nothing.",
		"tags": ["setup", "match", "vehicle", "parking", "player", "input", "district"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.declared_match({
		"vehicles": PARKED,
		"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 0,
		"human": { "actor": &"you", "side": &"defender" },
	})
	s.actor(&"you", &"player", Vector2(0, -40))
	s.actor(&"other", &"puppet", Vector2(60, -40))


func run(t: TestContext) -> void:
	var cars := _lone_cars(t)
	if not t.require(cars.size() >= 2, "premise: two cars parked on their own (%d)" % cars.size()):
		return
	if not await _drives_a_free_one(t, cars[0]):
		return
	await _never_an_occupied_one(t, cars[1])


## The parked cars with nothing else near and room to drive out, `{ car, way }`: `way` +1 forward,
## -1 back.
func _lone_cars(t: TestContext) -> Array:
	var vehicles: Array = t.world.match_handle.vehicles()
	var out: Array = []
	for car: Node2D in vehicles:
		if car.get("kind") != &"car" or vehicles.any(
			func(v: Node2D) -> bool:
				return v != car and v.global_position.distance_to(car.global_position) < ALONE,
		):
			continue
		var forward := VehicleFrame.forward(car)
		if VehicleFrame.gap_to_solid(car, -forward) > ROOM:
			out.append({ "car": car, "way": -1.0 })
		elif VehicleFrame.gap_to_solid(car, forward) > ROOM:
			out.append({ "car": car, "way": 1.0 })
	return out


func _bay_of(t: TestContext, car: Node2D) -> Dictionary:
	for bay: Dictionary in DistrictReads.get_bays(t.world.match_handle.district):
		if car.global_position.distance_to(bay["center"]) < 1.0:
			return bay
	return {}


## Press and let go of `action`.
func _tap(t: TestContext, action: String) -> void:
	Input.action_press(action)
	await t.frames(2)
	Input.action_release(action)
	await t.frames(1)


## The player presses Space beside door `door` of `car`; whether it sits within a while.
func _space_at(t: TestContext, car: Node2D, door: StringName) -> bool:
	var you := t.actor(&"you")
	you.global_position = VehicleFrame.stand_point(car, door)
	await t.seconds(0.3)
	await _tap(t, Keybinds.INTERACT)
	return await t.until(func(): return you.use.is_in_vehicle(), 6.0)


## Hold `action` for `seconds`, or until `done`.
func _hold(t: TestContext, action: String, seconds: float, done := Callable()) -> bool:
	Input.action_press(action)
	var reached := await t.until(
		func() -> bool: return done.is_valid() and done.call(), seconds,
	)
	Input.action_release(action)
	return reached


func _drives_a_free_one(t: TestContext, pick: Dictionary) -> bool:
	var car: Node2D = pick["car"]
	var bay := _bay_of(t, car)
	if not t.require(not bay.is_empty(), "premise: the car stands in a bay"):
		return false
	var you := t.actor(&"you")
	if not t.require(await _space_at(t, car, &"front_left"), "Space gets the player in"):
		return false
	t.expect_eq(Probe.seat_of(car, you), &"driver", "into the driver's seat")
	await t.seconds(1.0)
	var from := car.global_position
	var action := Keybinds.MOVE_UP if pick["way"] > 0.0 else Keybinds.MOVE_DOWN
	var out := func() -> bool:
		return (car.global_position.distance_to(from) > 120.0
				and not Geometry2D.is_point_in_polygon(car.global_position, bay["corners"]))
	if not t.require(await _hold(t, action, 4.0, out), "its keys drive the car out of its bay"):
		return false
	Input.action_press(Keybinds.RUN)
	await t.until(func(): return car.speed() < 1.0, 6.0)
	Input.action_release(Keybinds.RUN)
	await _tap(t, Keybinds.INTERACT)
	return t.require(
		await t.until(func(): return you.use.vehicle() == null, 8.0), "and it gets out again",
	)


func _never_an_occupied_one(t: TestContext, pick: Dictionary) -> void:
	var car: Node2D = pick["car"]
	var you := t.actor(&"you")
	var other := t.actor(&"other")
	# The player takes its step after the driver's from here: keys of its that reached the car from
	# the passenger's seat would have the last word, not be overwritten by the driver's.
	you.get_parent().move_child(you, -1)
	if not t.require(
		await VehicleRide.board_by(t, &"other", car, &"front_left"),
		"premise: someone takes the wheel of another car",
	):
		return
	await t.seconds(1.0)
	if not t.require(await _space_at(t, car, &"front_right"), "the player rides along"):
		return
	t.expect_eq(Probe.seat_of(car, you), &"passenger", "in the passenger's seat")
	await t.seconds(1.0)
	var from := car.global_position
	await _hold(t, Keybinds.MOVE_UP, 1.0)
	await _hold(t, Keybinds.MOVE_DOWN, 1.0)
	t.check(car.global_position.distance_to(from) < 1.0, "its keys move nothing from there")
	t.check(car.driver() == other, "the other still has the wheel")
	t.expect_eq(Probe.seat_of(car, you), &"passenger", "it never slides across")
	await _tap(t, Keybinds.INTERACT)
	if not t.require(await t.until(func(): return you.use.vehicle() == null, 8.0), "it gets out"):
		return
	await _by_the_drivers_door(t, car)


## With the driver's door free to open but for its seat being taken, Space beside it gets the
## player in by another door, never to the wheel.
func _by_the_drivers_door(t: TestContext, car: Node2D) -> void:
	var you := t.actor(&"you")
	you.global_position = VehicleFrame.stand_point(car, &"front_left")
	await t.seconds(0.3)
	if not t.require(car.cabin.door(&"front_left").is_clear(car, you, you.radius),
			"premise: only the driver keeps that door shut"):
		return
	if not t.require(await _space_at(t, car, &"front_left"), "Space still gets it in there"):
		return
	t.check(car.driver() == t.actor(&"other"), "but it does not take the wheel")
	t.check(Probe.seat_of(car, you) != &"driver", "nor the driver's seat")
