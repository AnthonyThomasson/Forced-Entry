extends GameTest
## P6 (#295, V1), straight and at 45 and 60 degrees (#296, P24): a standard bay is wide enough for a
## car to open both front doors, and a large bay for a van to open its front-left door, whatever
## is parked beside. Bays laid out from `WorldGenLotConfig` (`DistrictLots.bay_corners`) in an
## arena; a car in each neighbouring compact bay (the narrowest neighbours) standing against the
## line it shares with the bay under test, over its paint to the line's far edge, and level with
## the car along it (`_neighbour_at`; the straight row too). A puppet boards by the front doors
## and, each time, only that door opens. Then three controls, each with a neighbour 4 px nearer
## than that (the bay's slack gone): the car's front-left and front-right doors and the
## van's front-left door do not open.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
## The angles tried (degrees to the aisle, 90 straight), each in a region of the arena of its own,
## from this far down; the first back corner of a row is this far in (the mouths lean back).
const ANGLES := [90, 45, 60]
const REGION_TOP := { 90: 0.0, 45: 700.0, 60: 1500.0 }
const ORIGIN_X := 340.0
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
		"description": "Straight and angled bays: cars in both neighbouring compact bays against "
			+ "the shared lines; a car in a standard bay boards by each front door and a van in a "
			+ "large bay by its front-left door, only that door opening; a neighbour 4 px nearer "
			+ "blocks each.",
		"tags": ["vehicle", "worldgen", "parking", "bay", "door", "car", "van", "board", "angled"],
		"timeout": 360.0,
	}


func _id(base: String, angle: int) -> StringName:
	return StringName("%s_%d" % [base, angle])


## The bays of the car's row and the van's row at `angle`, each one's world corners: a compact,
## the bay under test, a compact.
func _row(angle: int, middle: String) -> Array[PackedVector2Array]:
	var top: float = REGION_TOP[angle] + (CAR_TOP if middle == "standard" else VAN_TOP)
	return Bays.slanted_row(["compact", middle, "compact"], angle, Vector2(ORIGIN_X, top))


## The unit vector along the vehicles' nose at `angle`, and the one out of their right side.
func _nose(angle: int) -> Vector2:
	return DistrictLots.bay_facing(angle, 1.0)


func _right(angle: int) -> Vector2:
	return _nose(angle).rotated(PI * 0.5)


## Where a car stands beside the bay under test, `row`'s `side` bay (0 the left, 2 the right): its
## side against the shared line, half a line's width past the line's centre, and level with the
## middle bay's car along that line, abeam of its doors. In a slanted row the neighbours' bays are
## staggered along the cars' axis: a compact neighbour centred in its own bay stands 126 px behind
## and 226 ahead of a standard bay's car at 45 degrees (73 behind and 130 ahead at 60), and its
## bay's back line limits how far it can slide. Level is where a neighbour is nearest the doors,
## so it covers any position along the line and is stronger than a car parked in its bay, which
## may stand partly clear of the door; a level car may stand partly outside its own bay.
func _neighbour_at(row: Array[PackedVector2Array], angle: int, side: int) -> Vector2:
	var corner := row[1][0] if side == 0 else row[1][1]
	var out := _right(angle) * (CAR.y * 0.5 - WorldGenLotConfig.line_width * 0.5)
	var level := (Bays.centre_of(row[1]) - corner).dot(-_nose(angle))
	return corner + (-out if side == 0 else out) + -_nose(angle) * level


## The gap (px) a door has to swing in between a body of half-width `half` in the middle of a bay
## `width` across and a neighbour standing as `_neighbour_at` says.
func _expected_gap(width: float, half: float) -> float:
	return width * 0.5 - half - WorldGenLotConfig.line_width * 0.5


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1300, 2300), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for angle: int in ANGLES:
		var rot := _nose(angle).angle()
		var cars := _row(angle, "standard")
		s.vehicle(_id("car", angle), &"car", Bays.centre_of(cars[1]), rot)
		s.vehicle(_id("car_left", angle), &"car", _neighbour_at(cars, angle, 0), rot)
		s.vehicle(_id("car_right", angle), &"car", _neighbour_at(cars, angle, 2), rot)
		var vans := _row(angle, "large")
		s.vehicle(_id("van", angle), &"van", Bays.centre_of(vans[1]), rot)
		s.vehicle(_id("van_left", angle), &"car", _neighbour_at(vans, angle, 0), rot)
		s.vehicle(_id("van_right", angle), &"car", _neighbour_at(vans, angle, 2), rot)
	s.actor(&"me", &"puppet", Vector2(1250, 320))


func run(t: TestContext) -> void:
	for angle: int in ANGLES:
		for base: String in ["car", "car_left", "car_right", "van", "van_left", "van_right"]:
			if not Probe.ready(t, _id(base, angle), [&"me"]):
				return
	await t.seconds(1.0)
	for angle: int in ANGLES:
		if not _premise(t, angle):
			return
		if not await _boardings(t, angle):
			return
		if not await _controls(t, angle):
			return


## The car boards by each front door and the van by its front-left (false: ends the test).
func _boardings(t: TestContext, angle: int) -> bool:
	var car := t.vehicle(_id("car", angle)) as Node2D
	return (
		await _boards(t, car, &"front_left", &"driver")
		and await _boards(t, car, &"front_right", &"passenger")
		and await _boards(t, t.vehicle(_id("van", angle)) as Node2D, &"front_left", &"driver")
	)


## A neighbour 4 px nearer blocks each of those doors (false: ends the test).
func _controls(t: TestContext, angle: int) -> bool:
	var car := t.vehicle(_id("car", angle)) as Node2D
	var van := t.vehicle(_id("van", angle)) as Node2D
	return (
		await _control(t, car, &"front_left", _id("car_left", angle), angle)
		and await _control(t, car, &"front_right", _id("car_right", angle), angle)
		and await _control(t, van, &"front_left", _id("van_left", angle), angle)
	)


## Premise: the bays are the spec's parallelograms, and each neighbour stands the gap the bay's
## width makes from the body under test, to within `GAP_WINDOW`, level with it (false: ends the
## test).
func _premise(t: TestContext, angle: int) -> bool:
	var standard: float = (WorldGenLotConfig.bay_sizes["standard"] as Vector2).x
	var large: float = (WorldGenLotConfig.bay_sizes["large"] as Vector2).x
	var cars := _row(angle, "standard")
	var vans := _row(angle, "large")
	for i in 3:
		var variant: String = ["compact", "standard", "compact"][i]
		if not t.require(
				Bays.is_spec_bay(cars[i], variant, angle)
				and Bays.is_spec_bay(vans[i], ["compact", "large", "compact"][i], angle),
				"%d: the bays are the spec's parallelograms" % angle,
		):
			return false
	var cases := [
		[&"car_left", &"car", _expected_gap(standard, CAR.y * 0.5)],
		[&"car_right", &"car", _expected_gap(standard, CAR.y * 0.5)],
		[&"van_left", &"van", _expected_gap(large, VAN.y * 0.5)],
		[&"van_right", &"van", _expected_gap(large, VAN.y * 0.5)],
	]
	for c: Array in cases:
		var neighbour := t.vehicle(_id(c[0], angle)) as Node2D
		var body := t.vehicle(_id(c[1], angle)) as Node2D
		var gap := _gap(neighbour, body, angle)
		var level := (neighbour.global_position - body.global_position).dot(_nose(angle))
		if not t.require(
				absf(gap - c[2]) <= GAP_WINDOW and absf(level) <= 0.5,
				"%d: %s stands %.1f px from the %s (the width makes it %.1f), %.1f off level"
					% [angle, c[0], gap, c[1], c[2], level],
		):
			return false
	return true


## The gap (px) between two bodies side by side, across the vehicles' width at `angle`.
func _gap(a: Node2D, b: Node2D, angle: int) -> float:
	var right := _right(angle)
	var la := _span(a, right)
	var lb := _span(b, right)
	return maxf(lb.x - la.y, la.x - lb.y)


## The least and the most of vehicle `v`'s outline along `direction`.
func _span(v: Node2D, direction: Vector2) -> Vector2:
	var out := Vector2(INF, -INF)
	for p in Bays.hull(v):
		out = Vector2(minf(out.x, p.dot(direction)), maxf(out.y, p.dot(direction)))
	return out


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
func _control(
	t: TestContext, v: Node2D, door: StringName, neighbour_id: StringName, angle: int
) -> bool:
	var neighbour := t.vehicle(neighbour_id) as Node2D
	var home := neighbour.global_position
	var rot := neighbour.global_rotation
	var toward := _right(angle) * signf((v.global_position - home).dot(_right(angle)))
	var before := _gap(neighbour, v, angle)
	await VehicleRide.move_vehicle(t, neighbour, home + toward * NEARER, rot)
	var gap := _gap(neighbour, v, angle)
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
	await VehicleRide.move_vehicle(t, neighbour, home, rot)
	return true
