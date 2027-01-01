extends GameTest
## V6 / V13 (#360): a vehicle is a free 3D body that leads its 2D footprint and leans on its
## suspension, but never flips: struck far harder than a round can at its roof, at its sill and at
## its nose, blow after blow, and driven flat out into a wall, it rocks, its lean never passing the
## cap of 3.5 degrees, left on the floor, and stands level again. So does a car a burst far harder
## than a grenade's goes off beside, and one a van at top speed runs into the side of, and the van.
## Rocked as hard toward each side, end and corner, a car's and a van's hull never comes within the
## solver's reach of the floor.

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
## How near a floor the solver already meets it (px): `speculative_contact_distance`.
const REACH := 1.5
## The car struck again and again is asked to stay clear of the floor up to here (px down the arena,
## short of its south wall): it reaches that wall at four times any top speed, and the wall's push
## drives it into the floor however it leans.
const SHORT_OF_WALL := 2700.0
## Where the fans stand, clear of the arena, on a floor of their own.
const FAN_AT := Vector2(800, 4000)
## The blows that rock a car and a van each way: kind, its impulse's size, how high it lands, and
## the point of the body it rocks toward (its ends, its sides and its wheels' four corners).
const FANS := [
	[&"car", 120_000.0, 55.0, Vector2(70.0, 50.0)],
	[&"van", 210_000.0, 70.0, Vector2(85.0, 57.0)],
]
## Where the car a burst goes off beside stands, and how far (px) off its flank the burst is.
const BLASTED_AT := Vector2(3000, 500)
const BLAST_OFF := 30.0
## The burst's shove on a car, far past a grenade's, and how high over the floor it goes off: at the
## car's roof.
const BLAST := 120_000.0
const BLAST_UP := 51.5
## Where the car a van runs into stands, side on, and where the van starts, at its top speed.
const RAMMED_AT := Vector2(3600, 1400)
const RAMMER_AT := Vector2(2900, 1400)
const VAN_TOP := 880.0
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
	s.vehicle(&"blasted", &"car", BLASTED_AT)
	s.vehicle(&"rammed", &"car", RAMMED_AT, PI * 0.5)
	s.vehicle(&"rammer", &"van", RAMMER_AT)
	for i in FANS.size() * _ways(Vector2.ONE).size():
		var at := FAN_AT + Vector2(1300 * (i % 4), 1100 * int(i / 4.0))
		s.vehicle(_fan(i), FANS[int(i / 8.0)][0], at)


## The eight ways toward the sides, ends and corners of a body whose corner is at `corner`.
func _ways(corner: Vector2) -> Array:
	var ways: Array = []
	for x: float in [-1.0, 0.0, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			if x != 0.0 or y != 0.0:
				ways.append(Vector2(x * corner.x, y * corner.y).normalized())
	return ways


func _fan(i: int) -> StringName:
	return StringName("f%d" % i)


func run(t: TestContext) -> void:
	await t.seconds(1.0)
	for blow: Array in BLOWS:
		if not Probe.ready(t, blow[0]):
			return
	var crasher := t.vehicle(&"crasher") as Node2D
	if not t.require(TwinSpace.leader_of(crasher) != null, "the car's truth is a 3D body"):
		return
	var runs: Array[Dictionary] = []
	var ids: Array = (
		BLOWS.map(func(blow): return blow[0]) + [&"crasher", &"blasted", &"rammed", &"rammer"]
	)
	for id in ids:
		runs.append({ "worst": 0.0, "lifted": 0.0, "slid": (t.vehicle(id) as Node2D).position })
	var touched := {}
	for id in ids:
		touched[id] = false
	crasher.set("linear_velocity", Vector2(1280.0, 0.0))
	t.vehicle(&"rammer").set("linear_velocity", Vector2(VAN_TOP, 0.0))
	_burst_beside(t, &"blasted")
	for frame in 150:
		for i in BLOWS.size():
			if frame < BLOWS[i][4]:
				_strike(t, BLOWS[i])
		await t.frames(1)
		for i in ids.size():
			var v := t.vehicle(ids[i])
			runs[i]["worst"] = maxf(runs[i]["worst"], Street.tilt(v))
			runs[i]["lifted"] = maxf(runs[i]["lifted"], Street.height(v))
			if ids[i] != &"again" or (v as Node2D).position.y < SHORT_OF_WALL:
				touched[ids[i]] = touched[ids[i]] or not Street.clear_of_floors(t, v, REACH)
	await t.seconds(2.0)
	var climbing := ids.find(&"again")
	for i in ids.size():
		if i != climbing:
			_judge(t, ids[i], runs[i])
	# the car driven into the wall at four times any top speed is slow to climb out of it
	await t.seconds(4.0)
	_judge(t, ids[climbing], runs[climbing])
	for i in ids.size():
		t.check(not touched[ids[i]], "the %s car's hull never nears the floor" % ids[i])
	await _rock_every_way(t)


## Every car and van of the fans is shoved high toward one side, end or corner at once: it rocks,
## and its hull never comes within the solver's reach of the floor.
func _rock_every_way(t: TestContext) -> void:
	Street.lay(t, Rect2(FAN_AT - Vector2(1000, 1000), Vector2(6000, 5500)), "sidewalk", "FanFloor")
	await t.frames(3)
	var ways: Array = []
	var near: Array[bool] = []
	var worst: Array[float] = []
	for fan: Array in FANS:
		for way: Vector2 in _ways(fan[3]):
			var i := ways.size()
			Knockback.push(t.vehicle(_fan(i)), way * fan[1], Vector2.ZERO, fan[2])
			ways.append(way)
			near.append(false)
			worst.append(0.0)
	for _frame in 90:
		await t.frames(1)
		for i in ways.size():
			var v := t.vehicle(_fan(i))
			near[i] = near[i] or not Street.clear_of_floors(t, v, REACH)
			worst[i] = maxf(worst[i], Street.tilt(v))
	for i in ways.size():
		var what := "the %s rocked toward %s" % [FANS[int(i / 8.0)][0], ways[i].snappedf(0.01)]
		t.check(worst[i] >= ROCKED, "%s rocks (%.2f deg)" % [what, rad_to_deg(worst[i])])
		t.check(not near[i], "%s keeps its hull clear of the floor (%.2f deg)"
			% [what, rad_to_deg(worst[i])])


## A frag grenade's burst, its shove far past a grenade's and uncapped and with no fragments, off
## the left flank of the vehicle `id`, up at its roof.
func _burst_beside(t: TestContext, id: StringName) -> void:
	var v := t.vehicle(id) as Node2D
	var spec := GrenadeConfig.blast_spec(&"frag")
	spec.fragments.count = 0
	spec.blast.impulse = BLAST
	spec.blast.max_speed = INF
	var flank: float = Street.OUTLINE[&"car"][0].y
	var at := v.global_position + Vector2(0.0, -flank - BLAST_OFF)
	Explosion.frag(at, t.world, null, spec, BLAST_UP)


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
	# vehicles meet near their centres of mass: a ram rocks the one struck less than a shove at its
	# roof does
	var least := LEVEL if id == &"rammed" else ROCKED
	if not id in [&"crasher", &"rammer"]:
		t.check(
			run_of["worst"] >= least,
			"the %s car rocks (%.2f deg)" % [id, rad_to_deg(run_of["worst"])],
		)
	t.check(run_of["lifted"] < 2.0, "the %s car is not thrown up (%.2f px)"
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
