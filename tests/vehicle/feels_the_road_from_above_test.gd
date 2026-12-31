extends GameTest
## V13 (#360): a car and a van thrown up off a road, near the world's origin, where the twin space's
## ground plane lies a kerb above that road: in the air their wheels feel the road far below them,
## never the plane, so nothing pushes on them until they reach the road again; they land on it.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const KINDS: Array[StringName] = [&"car", &"van"]
## The road and where each stands on it, outside the arena and within the ground plane.
const ROAD_RECT := Rect2(-950, -900, 700, 700)
const SPOTS: Array[Vector2] = [Vector2(-600, -700), Vector2(-600, -400)]
## How fast each is thrown up (px/s): some 14 px off the road.
const THROWN := 120.0
## Its wheels are off the road from this far above it (px): beyond any spring's reach.
const AIRBORNE := 6.0
const GRAVITY := 412.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle in the air feels the road under it, not the ground plane",
		"description": "A car and a van thrown up off a road near the origin fall freely until "
			+ "they reach it again: nothing kicks them off the ground plane above it.",
		"tags": ["vehicle", "car", "van", "3d", "floor", "street", "suspension"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 600), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for i in KINDS.size():
		s.vehicle(KINDS[i], KINDS[i], Vector2(250, 150 + 300 * i))


func run(t: TestContext) -> void:
	Street.lay(t, ROAD_RECT, "asphalt", "Road")
	await t.frames(3)
	for i in KINDS.size():
		if not Probe.ready(t, KINDS[i], []):
			return
		(t.vehicle(KINDS[i]) as Node2D).global_position = SPOTS[i]
	await t.seconds(2.0)
	for i in KINDS.size():
		var v := t.vehicle(KINDS[i])
		if not t.require(absf(Street.height(v) - Street.ROAD) < 0.25,
				"premise: the %s rests on the road (%.2f px)" % [KINDS[i], Street.height(v)]):
			return
		if not t.require(_plane_over(t, SPOTS[i]), "premise: the ground plane lies over that road"):
			return
	for kind: StringName in KINDS:
		var lead := TwinSpace.leader_of(t.vehicle(kind))
		lead.call(&"wake")
		lead.set("linear_velocity", Vector3.UP * THROWN * RenderConfig.unit)
	await _fall(t)


## Whether the twin space's ground plane is found at the pavement's height under `at`.
func _plane_over(t: TestContext, at: Vector2) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(at, 20.0), PlanSpace.lift(at, -20.0), PhysicsLayers.TWIN_GROUND)
	var hit: Dictionary = t.world.twin_space().space().intersect_ray(query)
	return not hit.is_empty() and absf(PlanSpace.height_of(hit["position"])) < 0.01


## Watch them up and down: every step taken from well above the road changes their speed by
## gravity alone, and they come to rest on the road.
func _fall(t: TestContext) -> void:
	var seen := {}
	for kind: StringName in KINDS:
		seen[kind] = {
			"height": -INF, "rising": 0.0, "aloft": 0, "pushed": 0.0, "read": Street.ROAD,
		}
	for frame in 90:
		await t.frames(1)
		for kind: StringName in KINDS:
			_sample(t.vehicle(kind), seen[kind])
	for kind: StringName in KINDS:
		_judge(t, kind, seen[kind])


## One step of a vehicle: from well above the road, how far its speed strayed from gravity's and
## what a wheel read that was not the road.
func _sample(v: Node, seen: Dictionary) -> void:
	var rising: float = (TwinSpace.leader_of(v).get("linear_velocity") as Vector3).y \
			/ RenderConfig.unit
	if float(seen["height"]) - Street.ROAD > AIRBORNE:
		seen["aloft"] += 1
		var gravity := GRAVITY / Engine.physics_ticks_per_second
		seen["pushed"] = maxf(seen["pushed"], absf(rising - float(seen["rising"]) + gravity))
		for under: float in Street.suspension(v).get(&"ground"):
			if absf(under - Street.ROAD) > 0.01:
				seen["read"] = under
	seen["height"] = Street.height(v)
	seen["rising"] = rising


func _judge(t: TestContext, kind: StringName, seen: Dictionary) -> void:
	t.check(int(seen["aloft"]) > 10,
		"premise: the %s is thrown well off the road (%d steps)" % [kind, seen["aloft"]])
	t.check(is_equal_approx(seen["read"], Street.ROAD),
		"the %s's wheels feel the road from above (read %.1f px)" % [kind, seen["read"]])
	t.check(float(seen["pushed"]) < 0.2,
		"nothing pushes the %s in the air (%.1f px/s off gravity in a step)"
			% [kind, seen["pushed"]])
	var height := Street.height(t.vehicle(kind))
	t.check(absf(height - Street.ROAD) < 0.25,
		"the %s comes down onto the road (%.2f px)" % [kind, height])
