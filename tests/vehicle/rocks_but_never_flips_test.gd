extends GameTest
## V6 / V10 (#360): a vehicle is a free 3D body that leads its 2D footprint and leans on its
## suspension, but never flips: struck far harder than a round can at its roof, at its sill and at
## its nose, blow after blow, and driven flat out into a wall, it rocks, its lean never passing the
## cap of 3.5 degrees, left on the floor, and stands level again.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## A shove far past what a person or a round gives (impulse, px/s x mass).
const BLOW := 400_000.0
## The spec's tilt cap, and what a step may overshoot it by before it is turned back.
const CAP := deg_to_rad(3.5)
const OVER := deg_to_rad(0.3)
const ROCKED := deg_to_rad(1.0)
const LEVEL := deg_to_rad(0.2)
## The arena floor's top (px).
const FLOOR := 0.1
## Each blow: the vehicle it strikes, its impulse, where on the body (px from the origin, in the
## car's frame), how high and how many frames in a row.
const BLOWS := [
	[&"roof", Vector2(0.0, BLOW), Vector2(60.0, -55.0), 55.0, 1],
	[&"sill", Vector2(0.0, -BLOW), Vector2(0.0, 55.0), 2.0, 1],
	[&"nose", Vector2(-BLOW, 0.0), Vector2(110.0, 0.0), 58.0, 1],
	[&"again", Vector2(0.0, BLOW * 0.3), Vector2(0.0, -55.0), 55.0, 20],
]


func describe() -> Dictionary:
	return {
		"name": "A vehicle rocks but never flips",
		"description": "Huge shoves at the roof, the sill and the nose, and a crash at top speed: "
			+ "the car rocks within 3.5 degrees and stands level again.",
		"tags": ["vehicle", "car", "3d", "physics", "suspension", "tilt"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 6000, 2800), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for i in BLOWS.size():
		s.vehicle(BLOWS[i][0], &"car", Vector2(1000, 300 + 500 * i))
	s.vehicle(&"crasher", &"car", Vector2(4000, 2400))


func run(t: TestContext) -> void:
	await t.seconds(1.0)
	for blow: Array in BLOWS:
		if not Probe.ready(t, blow[0]):
			return
	var crasher := t.vehicle(&"crasher") as Node2D
	if not t.require(TwinSpace.leader_of(crasher) != null, "the car's truth is a 3D body"):
		return
	var runs: Array[Dictionary] = []
	var ids: Array = BLOWS.map(func(blow): return blow[0]) + [&"crasher"]
	for id in ids:
		runs.append({ "worst": 0.0, "lifted": 0.0, "slid": (t.vehicle(id) as Node2D).position })
	crasher.set("linear_velocity", Vector2(1280.0, 0.0))
	for frame in 150:
		for i in BLOWS.size():
			if frame < BLOWS[i][4]:
				_strike(t, BLOWS[i])
		await t.frames(1)
		for i in ids.size():
			var v := t.vehicle(ids[i])
			runs[i]["worst"] = maxf(runs[i]["worst"], Street.tilt(v))
			runs[i]["lifted"] = maxf(runs[i]["lifted"], Street.height(v))
	await t.seconds(2.0)
	for i in ids.size():
		_judge(t, ids[i], runs[i])


func _strike(t: TestContext, blow: Array) -> void:
	Knockback.push(t.vehicle(blow[0]), blow[1], blow[2], blow[3])


func _judge(t: TestContext, id: StringName, run_of: Dictionary) -> void:
	var v := t.vehicle(id) as Node2D
	var moved := v.position.distance_to(run_of["slid"])
	t.check(moved > 20.0, "premise: the %s blow moved it (%.0f px)" % [id, moved])
	t.check(
		run_of["worst"] <= CAP + OVER,
		"the %s car never leans past the cap (%.2f deg)" % [id, rad_to_deg(run_of["worst"])],
	)
	if id != &"crasher":
		t.check(
			run_of["worst"] >= ROCKED,
			"the %s car rocks (%.2f deg)" % [id, rad_to_deg(run_of["worst"])],
		)
	t.check(run_of["lifted"] < 9.0, "the %s car is not thrown up (%.2f px)"
		% [id, run_of["lifted"]])
	t.expect_near(Street.height(v), FLOOR, 0.25, "the %s car stands on the floor again" % id)
	t.check(
		Street.tilt(v) <= LEVEL,
		"the %s car stands level again (%.3f deg)" % [id, rad_to_deg(Street.tilt(v))],
	)
	var body := PlanSpace.plan_of(TwinSpace.leader_of(v).global_position)
	t.check(
		v.global_position.distance_to(body) < 0.5,
		"the %s car's 2D body is the footprint, under the 3D body" % id,
	)
