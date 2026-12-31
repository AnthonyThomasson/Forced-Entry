extends GameTest
## V10 (#360): a vehicle's hull and the skirt under it are one body to a round. A line that crosses
## both (along the floor's edge of the hull, or falling out of it) penetrates once: one hit, one
## dent, and the speed one pass costs.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Projectile := preload("res://scenes/projectile/projectile.gd")
## A round that goes through and keeps flying.
const POWER := 10.0
## Lengthwise along the car from off its nose: low enough to meet the body under the raised nose and
## the raised hull amidships; and well up, where only the hull is.
const LOW := 7.0
const HIGH := 20.0
## Across the car from off its right side, falling: in through the hull's side, out through its
## underside.
const FROM := 8.5
const FALL := -0.025
const HALF := Vector2(110, 55)
## Frames a round takes to get past the car, short of the arena's wall.
const PAST := 6


func describe() -> Dictionary:
	return {
		"name": "A round through a vehicle's skirt and hull is one hit",
		"description": "Penetrating rounds whose line crosses both the hull and the skirt under it "
			+ "strike the car once: one hit, one dent, one loss of speed.",
		"tags": ["vehicle", "car", "projectile", "penetration", "skirt"],
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 1400), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.set_static(BallisticsPenetrationConfig, &"penetrate_deflect_max_deg", 0.0)
	s.vehicle(&"high", &"car", Vector2(600, 250))
	s.vehicle(&"low", &"car", Vector2(600, 600))
	s.vehicle(&"falling", &"car", Vector2(600, 950))


func run(t: TestContext) -> void:
	for id: StringName in [&"high", &"low", &"falling"]:
		if not Probe.ready(t, id):
			return
	var high: float = await _fire(t, &"high", Vector2(HALF.x + 40.0, 0), Vector2.LEFT, _shot(HIGH))
	if not t.require(high > 0.0 and high < BallisticsFlightConfig.projectile_speed,
			"premise: a round through the hull alone slows and flies on (%.0f)" % high):
		return
	var low: float = await _fire(t, &"low", Vector2(HALF.x + 40.0, 0), Vector2.LEFT, _shot(LOW))
	var falling: float = await _fire(t, &"falling", Vector2(0, HALF.y + 40.0), Vector2.UP,
			_shot(FROM, FALL))
	t.expect_near(low, high, 8.0, "lengthwise, the low round loses one pass's speed")
	t.expect_near(falling, high, 8.0, "falling through, the round loses one pass's speed")


## A penetrating round at `height` px, climbing at `rise`.
func _shot(height: float, rise := 0.0) -> Shot:
	var shot := Shot.new()
	shot.penetration = POWER
	shot.height = height
	shot.rise = rise
	return shot


## Fire `shot` at vehicle `id` from `from` (in its frame) toward `way`; check it struck once and
## return the speed it flies on at.
func _fire(t: TestContext, id: StringName, from: Vector2, way: Vector2, shot: Shot) -> float:
	var car := t.vehicle(id) as Node2D
	var round_fired: Node = ProjectileSpawner.spawn(car.global_position + from, way, t.world, shot)
	await t.frames(PAST)
	var struck := t.events_of(&"hit", func(d): return d["victim"] == car)
	t.expect_eq(struck.size(), 1, "%s: one hit event" % id)
	t.expect_eq(car.hit_marks().size(), 1, "%s: one dent" % id)
	var speed: float = round_fired.speed if is_instance_valid(round_fired) else 0.0
	if is_instance_valid(round_fired):
		round_fired.queue_free()
	return speed
