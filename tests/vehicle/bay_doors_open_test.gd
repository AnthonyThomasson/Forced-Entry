extends GameTest
## P6 (#295, V1): a standard bay is wide enough for a car to open both front doors, and a large bay
## for a van to open its front-left door, whatever is parked beside. Bays laid out from
## `WorldGenLotConfig` in an arena; cars parked in both neighbouring bays, compact ones (the
## narrowest neighbours), each pushed to the line it shares with the bay under test and, one forward
## and one back, out of step lengthwise: the worst a neighbour does inside its own lines. A puppet
## boards by the front doors and, each time, only that door opens. A control: with the neighbour 10
## px nearer than the lines let it, the front-left door no longer opens.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const LEFT := 40.0
const CAR_TOP := 40.0
const VAN_TOP := 340.0
## The spec's bodies (docs/vehicles.md): a car 220 x 110, a van 260 x 125.
const CAR := Vector2(220.0, 110.0)
## How much nearer than its lines let it the control's neighbour stands (px).
const TOO_NEAR := 10.0


func describe() -> Dictionary:
	return {
		"name": "A standard bay opens a car's front doors, a large bay a van's front-left door",
		"description": "Cars in both neighbouring (compact) bays pushed to the shared lines: a car "
			+ "in a standard bay boards by each front door and a van in a large bay by its "
			+ "front-left door, only that door opening; a neighbour 10 px too near blocks it.",
		"tags": ["vehicle", "worldgen", "parking", "bay", "door", "car", "van", "board"],
		"timeout": 60.0,
	}


## The bays of the car's row and the van's row: a compact, the bay under test, a compact.
func _car_row() -> Array[Rect2]:
	return Bays.row(["compact", "standard", "compact"], LEFT, CAR_TOP)


func _van_row() -> Array[Rect2]:
	return Bays.row(["compact", "large", "compact"], LEFT, VAN_TOP)


## Where a car stands in the compact bay `bay` beside the bay under test, pushed against the line
## it shares with it (`toward` -1: the bay is on its left, 1: on its right) and `slide` px
## forward (-1) or back (1) of the bay's middle lengthwise.
func _neighbour_at(bay: Rect2, toward: float, slide: float) -> Vector2:
	var half := WorldGenLotConfig.line_width * 0.5
	var x := bay.end.x - half - CAR.y * 0.5 if toward > 0.0 else bay.position.x + half + CAR.y * 0.5
	var spare := (bay.size.y - CAR.x) * 0.5 - half
	return Vector2(x, bay.get_center().y + slide * spare)


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 620, 660), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var cars := _car_row()
	s.vehicle(&"car", &"car", cars[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"car_left", &"car", _neighbour_at(cars[0], 1.0, -1.0), Bays.NOSE_IN)
	s.vehicle(&"car_right", &"car", _neighbour_at(cars[2], -1.0, 1.0), Bays.NOSE_IN)
	var vans := _van_row()
	s.vehicle(&"van", &"van", vans[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"van_left", &"car", _neighbour_at(vans[0], 1.0, 1.0), Bays.NOSE_IN)
	s.vehicle(&"van_right", &"car", _neighbour_at(vans[2], -1.0, -1.0), Bays.NOSE_IN)
	s.actor(&"me", &"puppet", Vector2(560, 320))


func run(t: TestContext) -> void:
	for id: StringName in [&"car", &"car_left", &"car_right", &"van", &"van_left", &"van_right"]:
		if not Probe.ready(t, id, [&"me"]):
			return
	await t.seconds(1.0)
	if not _premise(t):
		return
	var car := t.vehicle(&"car") as Node2D
	if not await _boards(t, car, &"front_left", &"driver"):
		return
	if not await _boards(t, car, &"front_right", &"passenger"):
		return
	if not await _boards(t, t.vehicle(&"van") as Node2D, &"front_left", &"driver"):
		return
	await _control(t, car)


## Premise: the neighbours' bodies stand inside their own lines against the shared one, and the
## gap to the car under test is what a car's door must clear (false: ends the test).
func _premise(t: TestContext) -> bool:
	var cars := _car_row()
	var vans := _van_row()
	var cases := [
		[&"car_left", cars[0], &"car", cars[1]], [&"car_right", cars[2], &"car", cars[1]],
		[&"van_left", vans[0], &"van", vans[1]], [&"van_right", vans[2], &"van", vans[1]],
	]
	for c: Array in cases:
		var neighbour := t.vehicle(c[0]) as Node2D
		var bay: Rect2 = c[1]
		var wide := Bays.overshoot(neighbour, Bays.inside_lines(bay))
		if not t.require(
				wide <= 0.5,
				"%s stands inside its own bay's lines (%.1f px over)" % [c[0], wide],
		):
			return false
		var gap := _gap(neighbour, t.vehicle(c[2]) as Node2D)
		if not t.require(
				gap > 30.0 and gap < 70.0,
				"%s stands a bay's line from the %s (%.1f px between the bodies)" % [
					c[0],
					c[2],
					gap,
				],
		):
			return false
	return true


## The gap (px) between two bodies side by side.
func _gap(a: Node2D, b: Node2D) -> float:
	var ba := Bays.box(a)
	var bb := Bays.box(b)
	return maxf(bb.position.x - ba.end.x, ba.position.x - bb.end.x)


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
	await t.seconds(1.0)
	return t.require(await VehicleRide.exit(t, &"me"), "and gets out again")


## Wait until every door of `v` is shut again (a door a character got out by is still closing).
func _shut(t: TestContext, v: Node2D) -> void:
	await t.until(
		func(): return v.doors().all(func(d): return float(d.get("open", 0.0)) < 0.02), 3.0
	)


## Control: the car's left neighbour moved `TOO_NEAR` px toward it, the front-left door stays shut.
func _control(t: TestContext, car: Node2D) -> void:
	var neighbour := t.vehicle(&"car_left") as Node2D
	var before := _gap(neighbour, car)
	await VehicleRide.move_vehicle(
		t, neighbour, neighbour.global_position + Vector2(TOO_NEAR, 0.0), Bays.NOSE_IN
	)
	if not t.require(
			is_equal_approx(before - _gap(neighbour, car), TOO_NEAR),
			"the left neighbour moved %.0f px nearer (the gap %.1f px)" % [
				TOO_NEAR,
				_gap(neighbour, car),
			],
	):
		return
	var me := t.actor(&"me")
	await VehicleRide.place(t, &"me", VehicleFrame.stand_point(car, &"front_left"))
	t.puppet(&"me").use()
	var watched: Dictionary = await Probe.watch_doors(
		t, car, func(): return me.use.is_in_vehicle(), 3.0
	)
	t.check(
		not Probe.opened(watched, 0.05).has(&"front_left"),
		"with the neighbour %.0f px too near the front-left door does not open (%s opened)"
			% [TOO_NEAR, Probe.opened(watched, 0.05)],
	)
