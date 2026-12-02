extends GameTest
## P6 (#295, V1): a standard bay is wide enough for a car to open both front doors, and a large bay
## for a van to open its front-left door, whatever is parked beside. Bays laid out from
## `WorldGenLotConfig` in an arena; a car in each neighbouring compact bay (the narrowest
## neighbours) standing against the line it shares with the bay under test, over its paint to the
## line's far edge. A puppet boards by the front doors and, each time, only that door opens. Then
## three controls, each with a neighbour 4 px nearer than that (the bay's slack gone): the car's
## front-left and front-right doors and the van's front-left door do not open.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const LEFT := 40.0
const CAR_TOP := 40.0
const VAN_TOP := 340.0
## The spec's bodies (docs/vehicles.md): a car 220 x 110, a van 260 x 125, and how far out a
## front door reaches from the body (docs/vehicles.md V1: the car's 54.06 px, the van's 51.26).
const CAR := Vector2(220.0, 110.0)
const VAN := Vector2(260.0, 125.0)
const CAR_DOOR := 54.06
const VAN_DOOR := 51.26
## How much nearer than the line's far edge the controls' neighbour stands (px), and how close
## the gaps must be to what the spec's widths make them.
const NEARER := 4.0
const GAP_WINDOW := 2.0


func describe() -> Dictionary:
	return {
		"name": "A standard bay opens a car's front doors, a large bay a van's front-left door",
		"description": "Cars in both neighbouring compact bays against the shared lines: a car in "
			+ "a standard bay boards by each front door and a van in a large bay by its "
			+ "front-left door, only that door opening; a neighbour 4 px nearer blocks each.",
		"tags": ["vehicle", "worldgen", "parking", "bay", "door", "car", "van", "board"],
		"timeout": 120.0,
	}


## The bays of the car's row and the van's row: a compact, the bay under test, a compact.
func _car_row() -> Array[Rect2]:
	return Bays.row(["compact", "standard", "compact"], LEFT, CAR_TOP)


func _van_row() -> Array[Rect2]:
	return Bays.row(["compact", "large", "compact"], LEFT, VAN_TOP)


## Where a car stands in the compact bay `bay` beside the bay under test: its side against the
## shared line, half a line's width past the line's centre (`toward` 1: the bay under test is on
## its right, -1: on its left), in the middle of the bay lengthwise.
func _neighbour_at(bay: Rect2, toward: float) -> Vector2:
	var line := bay.end.x if toward > 0.0 else bay.position.x
	var x := line + toward * WorldGenLotConfig.line_width * 0.5 - toward * CAR.y * 0.5
	return Vector2(x, bay.get_center().y)


## The gap (px) a door has to swing in between a body of half-width `half` in the middle of a bay
## `width` across and a neighbour standing as `_neighbour_at` says.
func _expected_gap(width: float, half: float) -> float:
	return width * 0.5 - half - WorldGenLotConfig.line_width * 0.5


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 620, 660), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var cars := _car_row()
	s.vehicle(&"car", &"car", cars[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"car_left", &"car", _neighbour_at(cars[0], 1.0), Bays.NOSE_IN)
	s.vehicle(&"car_right", &"car", _neighbour_at(cars[2], -1.0), Bays.NOSE_IN)
	var vans := _van_row()
	s.vehicle(&"van", &"van", vans[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"van_left", &"car", _neighbour_at(vans[0], 1.0), Bays.NOSE_IN)
	s.vehicle(&"van_right", &"car", _neighbour_at(vans[2], -1.0), Bays.NOSE_IN)
	s.actor(&"me", &"puppet", Vector2(560, 320))


func run(t: TestContext) -> void:
	for id: StringName in [&"car", &"car_left", &"car_right", &"van", &"van_left", &"van_right"]:
		if not Probe.ready(t, id, [&"me"]):
			return
	await t.seconds(1.0)
	if not _premise(t):
		return
	if await _boardings(t):
		await _controls(t)


## The car boards by each front door and the van by its front-left (false: ends the test).
func _boardings(t: TestContext) -> bool:
	var car := t.vehicle(&"car") as Node2D
	return (
		await _boards(t, car, &"front_left", &"driver")
		and await _boards(t, car, &"front_right", &"passenger")
		and await _boards(t, t.vehicle(&"van") as Node2D, &"front_left", &"driver")
	)


## A neighbour 4 px nearer blocks each of those doors.
func _controls(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if (
		await _control(t, car, &"front_left", &"car_left")
		and await _control(t, car, &"front_right", &"car_right")
	):
		await _control(t, t.vehicle(&"van") as Node2D, &"front_left", &"van_left")


## Premise: each neighbour stands the gap the bay's width makes from the body under test, to
## within `GAP_WINDOW` (false: ends the test).
func _premise(t: TestContext) -> bool:
	var standard: float = (WorldGenLotConfig.bay_sizes["standard"] as Vector2).x
	var large: float = (WorldGenLotConfig.bay_sizes["large"] as Vector2).x
	var cases := [
		[&"car_left", &"car", _expected_gap(standard, CAR.y * 0.5)],
		[&"car_right", &"car", _expected_gap(standard, CAR.y * 0.5)],
		[&"van_left", &"van", _expected_gap(large, VAN.y * 0.5)],
		[&"van_right", &"van", _expected_gap(large, VAN.y * 0.5)],
	]
	for c: Array in cases:
		var gap := _gap(t.vehicle(c[0]) as Node2D, t.vehicle(c[1]) as Node2D)
		if not t.require(
				absf(gap - c[2]) <= GAP_WINDOW,
				"%s stands %.1f px from the %s (the bay's width makes it %.1f)"
					% [c[0], gap, c[1], c[2]],
		):
			return false
	return true


## The gap (px) between two bodies side by side.
func _gap(a: Node2D, b: Node2D) -> float:
	var ba := Bays.box(a)
	var bb := Bays.box(b)
	return maxf(bb.position.x - ba.end.x, ba.position.x - bb.end.x)


## Wait until every door of `v` is shut again (a door a character got out by is still closing).
func _shut(t: TestContext, v: Node2D) -> void:
	await t.until(
		func(): return v.doors().all(func(d): return float(d.get("open", 0.0)) < 0.02), 3.0
	)


## Puppet `me` gets out of the vehicle it sits in (false: it stays in, the test has ended).
func _gets_out(t: TestContext) -> bool:
	await t.seconds(1.0)
	return t.require(await VehicleRide.exit(t, &"me"), "and gets out again")


## Puppet `me` boards `v` by `door`: only that door opens and it sits in `seat`; then it gets out
## (false: ends the test).
func _boards(t: TestContext, v: Node2D, door: StringName, seat: StringName) -> bool:
	var me := t.actor(&"me")
	await _shut(t, v)
	await VehicleRide.place(t, &"me", VehicleFrame.stand_point(v, door))
	t.puppet(&"me").use()
	var watched: Dictionary = await Probe.watch_doors(
		t, v, func(): return me.use.is_in_vehicle(), 8.0
	)
	if not t.require(watched["done"], "the character gets in by the %s's %s door" % [v.name, door]):
		return false
	t.expect_eq(
		Probe.opened(watched, 0.05),
		[door],
		"only the %s's %s door opened" % [v.name, door],
	)
	t.expect_eq(Probe.seat_of(v, me), seat, "it sits in the %s's %s seat" % [v.name, seat])
	return await _gets_out(t)


## Control: neighbour `neighbour_id` moved `NEARER` px toward `v`, the `door` that faces it does
## not open (the puppet may board by another); the neighbour goes back (false: ends the test).
func _control(t: TestContext, v: Node2D, door: StringName, neighbour_id: StringName) -> bool:
	var neighbour := t.vehicle(neighbour_id) as Node2D
	var home := neighbour.global_position
	var toward := signf(v.global_position.x - home.x)
	var before := _gap(neighbour, v)
	await VehicleRide.move_vehicle(
		t, neighbour, home + Vector2(toward * NEARER, 0.0), Bays.NOSE_IN
	)
	var gap := _gap(neighbour, v)
	if not t.require(
			absf(before - gap - NEARER) <= 0.5,
			"%s moved %.0f px nearer to the %s (the gap %.1f px)" % [
				neighbour_id,
				NEARER,
				v.name,
				gap,
			],
	):
		return false
	var me := t.actor(&"me")
	await _shut(t, v)
	await VehicleRide.place(t, &"me", VehicleFrame.stand_point(v, door))
	t.puppet(&"me").use()
	var watched: Dictionary = await Probe.watch_doors(
		t, v, func(): return me.use.is_in_vehicle(), 3.0
	)
	t.check(
		not Probe.opened(watched, 0.05).has(door),
		"with %s %.0f px nearer the %s's %s door does not open (%s opened)"
			% [neighbour_id, NEARER, v.name, door, Probe.opened(watched, 0.05)],
	)
	if me.use.is_in_vehicle() and not await _gets_out(t):
		return false
	await VehicleRide.move_vehicle(t, neighbour, home, Bays.NOSE_IN)
	return true
