extends GameTest
## V10 (#360): a fallen door's leaf lying across a kerb raises a wheel over the floor under it by no
## more than its 6 px, though it stands higher over the road, and the damper still follows that
## floor: the kerb under a leaf kicks a wheel as a bare kerb does.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
## Where the first lane's kerb line meets the leaf's middle.
const AT := Vector2(6000, 6000)
const APART := 1200.0
## The front right wheel's place in `suspension.ground`.
const FRONT_RIGHT := 1


func describe() -> Dictionary:
	return {
		"name": "A fallen door across a kerb raises a wheel by its own thickness",
		"description": "A door knocked down across the kerb stands higher over the road than it "
			+ "is thick; a wheel on it there is raised by 6 px at most, and the kerb under a door "
			+ "still jolts a car as a bare one does.",
		"tags": ["vehicle", "car", "3d", "suspension", "door", "kerb", "street"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 800), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"propped", &"car", Vector2(300, 200))
	s.vehicle(&"bare", &"car", Vector2(300, 400))
	s.vehicle(&"covered", &"car", Vector2(300, 600))


func run(t: TestContext) -> void:
	for lane in 3:
		_lay(t, AT + Vector2(0, APART * lane))
	# hung on the road, short of the kerb: its far end comes to rest on the pavement's edge
	var propped := Bumps.hang_door(t, AT - Vector2(55, 0), "Propped")
	await t.frames(3)
	if not Probe.ready(t, &"propped", []):
		return
	propped.take_damage(10_000.0)
	var flat := func() -> bool: return Bumps.lies_flat(propped)
	if not t.require(await t.until(flat, 8.0), "premise: the door falls flat"):
		return
	await t.seconds(1.0)
	var wheel := AT - Vector2(8, 0)
	var over_road := _leaf_top(t, wheel) - Street.ROAD
	if not t.require(over_road > 7.5, "premise: the leaf stands %.2f px over the road" % over_road):
		return
	var car := t.vehicle(&"propped") as Node2D
	car.global_position = wheel - Vector2(Street.AXLES[&"car"].x, Street.HALF_TRACK[&"car"])
	car.set("sleeping", false)
	await t.seconds(1.0)
	var raised: float = float(Bumps.felt(car)[FRONT_RIGHT]) - Street.ROAD
	t.check(raised >= 5.8 and raised <= 6.2, "the wheel on it is raised 6 px (%.2f)" % raised)
	await _climb(t)


## Two cars climb the kerb at 500 px/s, one with a door lying over its edge under the right wheels.
func _climb(t: TestContext) -> void:
	# hung on the kerb line: it lies on the pavement from the edge on
	var covered := Bumps.hang_door(t, AT + Vector2(0, APART * 2), "Covered")
	await t.frames(3)
	covered.take_damage(10_000.0)
	var flat := func() -> bool: return Bumps.lies_flat(covered)
	if not t.require(await t.until(flat, 8.0), "premise: the second door falls flat"):
		return
	await t.seconds(1.0)
	var cars: Array[Node2D] = [t.vehicle(&"bare") as Node2D, t.vehicle(&"covered") as Node2D]
	for i in cars.size():
		var front := Vector2(Street.AXLES[&"car"].x + 120.0, Street.HALF_TRACK[&"car"])
		cars[i].global_position = AT + Vector2(0, APART * (i + 1)) - front
	await t.seconds(1.0)
	for car: Node2D in cars:
		car.set("linear_velocity", Vector2(500, 0))
	var heights: Array = [[], []]
	var up := -1
	var on_door := false
	for frame in 40:
		await t.frames(1)
		for i in cars.size():
			heights[i].append(Street.height(cars[i]))
		# the left wheels are on the bare kerb in both lanes
		if up < 0 and float(Bumps.felt(cars[0])[0]) > Street.ROAD + 1.5:
			up = frame
		on_door = on_door or float(Bumps.felt(cars[1])[FRONT_RIGHT]) > Street.PAVEMENT + 5.8
	if not t.require(up >= 2 and on_door, "premise: both get up the kerb, one onto the door"):
		return
	var bare := _jolt(heights[0], up)
	var under := _jolt(heights[1], up)
	t.check(under >= bare,
			"the kerb under a door jolts it too (%.1f, bare %.1f px/s)" % [under, bare])


## The most a car's climbing speed (px/s) gains in one step about frame `at` of its `heights`.
func _jolt(heights: Array, at: int) -> float:
	var most := 0.0
	for f in range(maxi(at - 1, 2), at + 2):
		var gain: float = heights[f] - 2.0 * heights[f - 1] + heights[f - 2]
		most = maxf(most, gain * 60.0)
	return most


## A road up to the kerb line through `at`, the pavement past it.
func _lay(t: TestContext, at: Vector2) -> void:
	Street.lay(t, Rect2(at + Vector2(-600, -300), Vector2(600, 600)), "asphalt", "Road%d" % at.y)
	Street.lay(t, Rect2(at + Vector2(0, -300), Vector2(600, 600)), "sidewalk", "Walk%d" % at.y)


## How high (px) the fallen leaf's top is at the plan point `at`; -INF where none lies.
func _leaf_top(t: TestContext, at: Vector2) -> float:
	var ray := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(at, 30.0), PlanSpace.lift(at, -10.0), PhysicsLayers.TWIN_WALKOVER)
	var hit := TwinSpace.space_of(t.vehicle(&"propped")).intersect_ray(ray)
	return -INF if hit.is_empty() else PlanSpace.height_of(hit["position"])
