extends GameTest
## P5 (#295): a bay takes its vehicle. Bays laid out from `WorldGenLotConfig` (compact, standard,
## large, side by side, nose-in) in an arena, a real car parked in the middle of the compact bay and
## of the standard bay, a real van in the large bay: each lies wholly inside its bay's painted
## lines, with its body in the bay's depth. The bay sizes are World Generation's, the vehicles' are
## the Vehicles'.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VARIANTS := ["compact", "standard", "large"]
const LEFT := 40.0
const TOP := 40.0
## The spec's bodies (docs/vehicles.md): a car 220 x 110, a van 260 x 125.
const CAR := Vector2(220.0, 110.0)
const VAN := Vector2(260.0, 125.0)


func describe() -> Dictionary:
	return {
		"name": "A car fits a compact and a standard bay, a van a large one",
		"description": "Bays laid out from the lot tuning; a car in a compact bay and a standard "
			+ "bay and a van in a large bay each lie wholly inside the bay's painted lines.",
		"tags": ["vehicle", "worldgen", "parking", "bay", "car", "van"],
		"timeout": 20.0,
	}


func _bays() -> Array[Rect2]:
	return Bays.row(VARIANTS, LEFT, TOP)


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 360), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var bays := _bays()
	s.vehicle(&"compact", &"car", bays[0].get_center(), Bays.NOSE_IN)
	s.vehicle(&"standard", &"car", bays[1].get_center(), Bays.NOSE_IN)
	s.vehicle(&"large", &"van", bays[2].get_center(), Bays.NOSE_IN)


func run(t: TestContext) -> void:
	for id: StringName in [&"compact", &"standard", &"large"]:
		if not Probe.ready(t, id):
			return
	await t.seconds(1.0)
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
