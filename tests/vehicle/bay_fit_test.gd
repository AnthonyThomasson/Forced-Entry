extends GameTest
## P5 (#295): a bay takes its vehicle. Bays laid out from `WorldGenLotConfig` (compact, standard,
## large, side by side, nose-in) in an arena, a real car parked in the middle of the compact bay and
## of the standard bay, a real van in the large bay: each lies wholly inside its bay's painted
## lines, with its body in the bay's depth. The same at 45 and 60 degrees (P14): bays of an angled
## lot laid from `DistrictLots.bay_corners` (parallelograms, noses leaning toward the lot's far
## end), a vehicle parked along the bay's painted angle at its middle, its lines centred on the
## two sides and the back. The bay sizes are World Generation's, the vehicles' are the Vehicles'.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VARIANTS := ["compact", "standard", "large"]
const LEFT := 40.0
const TOP := 40.0
## Where the rows of angled bays start: their backs on this line (45 degrees' row first, 60's
## below), the first back corner this far in (the mouths lean back toward -x of the backs).
const ANGLED_TOP := [380.0, 800.0]
const ANGLED_LEFT := 340.0
## The spec's bodies (docs/vehicles.md): a car 220 x 110, a van 260 x 125.
const CAR := Vector2(220.0, 110.0)
const VAN := Vector2(260.0, 125.0)


func describe() -> Dictionary:
	return {
		"name": "A car fits a compact and a standard bay, a van a large one, straight or angled",
		"description": "Bays laid out from the lot tuning, straight and at 45 and 60 degrees; a "
			+ "car in a compact bay and a standard bay and a van in a large bay each lie wholly "
			+ "inside the bay's painted lines.",
		"tags": ["vehicle", "worldgen", "parking", "bay", "car", "van", "angled"],
		"timeout": 20.0,
	}


func _bays() -> Array[Rect2]:
	return Bays.row(VARIANTS, LEFT, TOP)


## The row of an angled lot at `angle` (index into `Bays.ANGLES`), as each bay's world corners.
func _angled(angle: int) -> Array[PackedVector2Array]:
	var top: float = ANGLED_TOP[Bays.ANGLES.find(angle)]
	return Bays.slanted_row(VARIANTS, angle, Vector2(ANGLED_LEFT, top))


## What kind of vehicle each variant's bay holds.
func _kind(variant: String) -> StringName:
	return &"van" if variant == "large" else &"car"


func _id(variant: String, angle: int) -> StringName:
	return StringName("%s_%d" % [variant, angle])


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1300, 1240), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var bays := _bays()
	s.vehicle(&"compact", &"car", bays[0].get_center(), Bays.NOSE_IN)
	s.vehicle(&"standard", &"car", bays[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"large", &"van", bays[2].get_center(), Bays.NOSE_IN)
	for angle: int in Bays.ANGLES:
		var corners := _angled(angle)
		for i in VARIANTS.size():
			s.vehicle(
				_id(VARIANTS[i], angle),
				_kind(VARIANTS[i]),
				Bays.centre_of(corners[i]),
				Bays.nose_in(angle),
			)


func run(t: TestContext) -> void:
	var ids: Array[StringName] = [&"compact", &"standard", &"large"]
	for angle: int in Bays.ANGLES:
		for variant: String in VARIANTS:
			ids.append(_id(variant, angle))
	for id in ids:
		if not Probe.ready(t, id):
			return
	await t.seconds(1.0)
	_straight(t)
	for angle: int in Bays.ANGLES:
		_angled_row(t, angle)


## P5 for the straight row.
func _straight(t: TestContext) -> void:
	var bays := _bays()
	var sizes := { &"compact": CAR, &"standard": CAR, &"large": VAN }
	for i in VARIANTS.size():
		var id := StringName(VARIANTS[i])
		var v := t.vehicle(id) as Node2D
		# Premise: the body is the spec's size (a body that is smaller fits anything), nose up.
		var box := Bays.box(v)
		if not t.require(
				box.size.is_equal_approx(Vector2(sizes[id].y, sizes[id].x)),
				"the %s's body is %s px nose-in (%s)" % [id, sizes[id], box.size],
		):
			return
		var lines := Bays.inside_lines(bays[i])
		t.check(
			Bays.overshoot(v, lines) <= 0.0,
			"the %s lies inside its bay's lines (%.1f px over; body %s, inside the lines %s)"
				% [id, Bays.overshoot(v, lines), box, lines],
		)
		t.check(
			box.position.y > bays[i].position.y and box.end.y < bays[i].end.y,
			"the %s's length is within the bay's depth %.0f (body %.0f to %.0f)"
				% [
					id,
					bays[i].size.y,
					box.position.y - bays[i].position.y,
					box.end.y - bays[i].position.y,
				],
		)


## P5 at `angle`: each vehicle lies inside its parallelogram's lines and within its depth.
func _angled_row(t: TestContext, angle: int) -> void:
	var corners := _angled(angle)
	for i in VARIANTS.size():
		var variant: String = VARIANTS[i]
		var id := _id(variant, angle)
		if not t.require(
				Bays.is_spec_bay(corners[i], variant, angle),
				"the %d degree %s bay is the spec's parallelogram (%s)" % [
					angle,
					variant,
					corners[i],
				],
		):
			return
		var v := t.vehicle(id) as Node2D
		if not _parked(t, v, corners[i], VAN if variant == "large" else CAR):
			return
		var over := Bays.slanted_overshoot(v, corners[i])
		t.check(
			over <= 0.0,
			"the %s lies inside its bay's lines (%.1f px over; body %s, bay %s)"
				% [id, over, Bays.box(v), corners[i]],
		)
		var past := Bays.past_mouth(v, corners[i])
		t.check(
			past <= 0.0,
			"the %s's tail is within the bay's depth (%.1f px past the mouth)" % [id, past],
		)


## Premise: vehicle `v` is the spec's `body` size (a body that is smaller fits anything), its length
## along the bay's sides and at the bay's middle (false: ends the test).
func _parked(t: TestContext, v: Node2D, corners: PackedVector2Array, body: Vector2) -> bool:
	var along := (corners[3] - corners[0]).normalized()
	var length := _extent(v, along)
	var width := _extent(v, Vector2(-along.y, along.x))
	return t.require(
		(
			absf(length - body.x) <= 0.5
			and absf(width - body.y) <= 0.5
			and Bays.centre_of(corners).distance_to(v.global_position) <= 0.5
		),
		"the %s is %s px along the bay's sides, at its middle (%.1f x %.1f)"
			% [v.name, body, length, width],
	)


## How far (px) vehicle `v`'s outline reaches along `direction` (unit): its extent there.
func _extent(v: Node2D, direction: Vector2) -> float:
	var low := INF
	var high := -INF
	for p in Bays.hull(v):
		low = minf(low, p.dot(direction))
		high = maxf(high, p.dot(direction))
	return high - low
