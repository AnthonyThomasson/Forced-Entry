extends GameTest
## #270, docs/civilians.md CV16: a vehicle hurts and kills a civilian as it does anyone. An empty
## car rolling past harm_kill_speed strikes one standing ahead of it.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
## The gap (px) between the car's nose and the civilian.
const GAP := 8.0


func describe() -> Dictionary:
	return {
		"name": "A car kills a civilian",
		"description": "An empty car rolling fast strikes a standing civilian, which dies.",
		"tags": ["ai", "civilian", "vehicle", "car", "collision", "damage"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 600), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"car", &"car", Vector2(400, 300))
	s.actor(&"civ", &"civilian", Vector2(100, 520))


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car"):
		return
	var kill: Variant = Probe.config_value(&"VehicleCollisionConfig", &"harm_kill_speed")
	if not t.require(kill != null, "premise: harm_kill_speed exists"):
		return
	var car := t.vehicle(&"car") as Node2D
	var civ := t.actor(&"civ")
	var ahead := VehicleFrame.forward(car)
	civ.global_position = VehicleFrame.edge(car, ahead) + ahead * (civ.radius + GAP)
	await t.frames(5)
	t.require(
		not civ.health.is_dead and civ.health.current == civ.health.maximum,
		"premise: unhurt",
	)
	car.set("linear_velocity", ahead * (float(kill) + 40.0))
	t.check(await t.until(func() -> bool: return civ.health.is_dead, 2.0), "the car kills it")
