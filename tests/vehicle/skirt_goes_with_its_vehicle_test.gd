extends GameTest
## V10 (#360): the skirt under a vehicle's hull is where the vehicle is: under it at speed, moved
## with it at once when a script moves it, and gone from every query the moment it leaves the world.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const HALF := Vector2(110, 55)
## A line this high passes under the hull between the axles.
const LOW := 2.0
const FAST := 1280.0


func describe() -> Dictionary:
	return {
		"name": "A vehicle's skirt goes where its vehicle goes",
		"description": "The body under the raised hull stays under it at top speed, follows a "
			+ "script's move at once and leaves the queries when the vehicle is removed.",
		"tags": ["vehicle", "car", "3d", "skirt", "twin"],
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 1200), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"moved", &"car", Vector2(400, 300))
	s.vehicle(&"removed", &"car", Vector2(400, 600))
	s.vehicle(&"fast", &"car", Vector2(400, 900))


func run(t: TestContext) -> void:
	for id: StringName in [&"moved", &"removed", &"fast"]:
		if not Probe.ready(t, id):
			return
	await t.seconds(0.5)
	_move(t)
	_remove(t)
	await _drive(t)


## Whether a line low across the body at plan point `at` meets the skirt of `car`.
func _skirt_at(t: TestContext, car: Object, at: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(at + Vector2(0, -HALF.y - 40.0), LOW),
		PlanSpace.lift(at + Vector2(0, HALF.y + 40.0), LOW),
		PhysicsLayers.TWIN_SKIRT,
	)
	var hit: Dictionary = t.world.twin_space().space().intersect_ray(ray)
	return not hit.is_empty() and TwinSpace.owner_of(hit["collider"]) == car


## A parked car put elsewhere by a script: the twin space's own updates take it up, with no frame
## in between, so its skirt must be there already.
func _move(t: TestContext) -> void:
	var car := t.vehicle(&"moved") as Node2D
	var was := car.global_position
	t.require(_skirt_at(t, car, was), "premise: a line under the parked car meets its skirt")
	car.global_position = was + Vector2(800, 0)
	for i in TwinSpace.PARK_SPREAD:
		t.world.twin_space().update()
	t.check(_skirt_at(t, car, was + Vector2(800, 0)), "the skirt is where the car was put")
	t.check(not _skirt_at(t, car, was), "and no longer where it stood")


func _remove(t: TestContext) -> void:
	var car := t.vehicle(&"removed") as Node2D
	var at := car.global_position
	t.require(_skirt_at(t, car, at), "premise: a line under the second car meets its skirt")
	car.get_parent().remove_child(car)
	var ray := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(at + Vector2(0, -HALF.y - 40.0), LOW),
		PlanSpace.lift(at + Vector2(0, HALF.y + 40.0), LOW),
		PhysicsLayers.TWIN_SKIRT,
	)
	t.check(t.world.twin_space().space().intersect_ray(ray).is_empty(),
			"a removed car's skirt is in no query at once")
	car.queue_free()


## At top speed the skirt is under the middle of the car and ends where its tail does, every frame.
func _drive(t: TestContext) -> void:
	var car := t.vehicle(&"fast") as Node2D
	car.set("linear_velocity", Vector2(FAST, 0))
	var worst := 0.0
	for i in 60:
		await t.frames(1)
		# the 3D body is the truth this frame; its 2D handle is written after this test resumes
		var at := PlanSpace.plan_of(TwinSpace.leader_of(car).global_position)
		var ray := PhysicsRayQueryParameters3D.create(
			PlanSpace.lift(at + Vector2(-HALF.x - 100.0, 0), LOW),
			PlanSpace.lift(at, LOW),
			PhysicsLayers.TWIN_SKIRT,
		)
		var hit: Dictionary = t.world.twin_space().space().intersect_ray(ray)
		var tail := PlanSpace.plan_of(hit["position"]).x if not hit.is_empty() else INF
		worst = maxf(worst, absf(tail - (at.x - HALF.x)))
	t.require(car.speed() > 900.0, "premise: the car is still fast (%.0f)" % car.speed())
	t.check(worst < 1.0, "the skirt's tail is the car's at speed (%.1f px off at most)" % worst)
