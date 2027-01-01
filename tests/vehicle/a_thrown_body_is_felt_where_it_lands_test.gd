extends GameTest
## V13 (#360): a dead body a blast has thrown is felt where it comes to rest, not where it lay
## before: its thickness is read, then it is thrown off while a car idles, and a wheel set down
## where it lands stands on it.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const LAID := Vector2(900, 500)
## The blast's throw (px/s), and the least it must carry the body (px): more than `bump_reach`
## (100 px), so that a wheel there is too far from the old place to feel anything by it.
const THROW := Vector2(700, 0)
const CARRIED := 110.0
## The front right wheel's place in `suspension.ground`, and the arena floor's height (px).
const FRONT_RIGHT := 1
const FLOOR := 0.1
## A body's trunk is 6 px thick or more: a wheel on it is raised this much.
const FELT := 5.8


func describe() -> Dictionary:
	return {
		"name": "A thrown body is felt where it lands",
		"description": "A dead body is read by a car's wheels, blasted away while the car idles "
			+ "and felt again under a wheel where it comes to rest.",
		"tags": ["vehicle", "car", "3d", "suspension", "body", "death", "blast"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1800, 1000), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"car", &"car", Vector2(300, 200))
	s.actor(&"dead", &"puppet", Vector2(1500, 800))


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car", []):
		return
	var car := t.vehicle(&"car") as Node2D
	var dead: Node2D = t.actor(&"dead")
	if not await Bumps.lay_dead(t, [dead], [LAID]):
		return
	car.get("drive").start_engine()
	var was: Vector2 = dead.health.blood_origin()
	await _wheel_on(t, car, was)
	if not t.require(_felt(car) >= FELT, "premise: the wheel feels it (%.2f px)" % _felt(car)):
		return
	await VehicleRide.move_vehicle(t, car, Vector2(300, 200), 0.0)
	dead.anatomy.ragdoll.blast(THROW)
	await t.frames(2)
	var settled := func() -> bool: return dead.anatomy.ragdoll.is_settled()
	if not t.require(await t.until(settled, 8.0), "premise: it comes to rest again"):
		return
	var at: Vector2 = dead.health.blood_origin()
	if not t.require(at.distance_to(was) >= CARRIED,
			"premise: thrown %.0f px" % at.distance_to(was)):
		return
	await _wheel_on(t, car, at)
	t.check(not Street.asleep(car), "premise: the car has idled throughout")
	t.check(_felt(car) >= FELT, "the wheel feels it where it lies (%.2f px)" % _felt(car))


## Move `car` so that its front right wheel stands at `point`, and let it rest a moment.
func _wheel_on(t: TestContext, car: Node2D, point: Vector2) -> void:
	var wheel := Vector2(Street.AXLES[&"car"].x, Street.HALF_TRACK[&"car"])
	await VehicleRide.move_vehicle(t, car, point - wheel, 0.0)
	await t.seconds(0.5)


func _felt(car: Node2D) -> float:
	return float(Bumps.felt(car)[FRONT_RIGHT]) - FLOOR
