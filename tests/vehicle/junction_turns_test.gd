extends GameTest
## #343: a real car and a real van make every left and right turn of a district's junctions at low
## speed. In a generated district with curbside parking on, at the config's own road widths, the
## sixteen junctions' turns are listed from the layout, grouped by shape (what lies on each side of
## both roads: sidewalk, parking lane, kerb extension or the shells), and a car and a van drive one
## turn of each shape, a seated puppet steering along a line it planned (`turn_driver_probe.gd`;
## it may use the opposite lane before, in and after the junction). Every physics frame the body's
## whole outline keeps off the sidewalks and kerb extensions and inside the streets, and nothing
## solid is touched; each takes the arc at low speed (neither faster nor much slower on average)
## and ends on the exit arm, straight. A control shows the check sees a driven vehicle touch a
## sidewalk: a van turning right between two roads of 200 px, from the middle of one into the
## middle of the other on full lock, starts clear, is at speed, and goes over at the junction's
## corner.
##
## **A green run is not proof that shipped vehicles can drive a district.** Until #360 a real
## vehicle stops at the seams between street floor slabs, so this test's own cars and vans (the
## control's too) drive on a stand-in hull (`hull_stand_in_probe.gd`), valid only at this low
## speed. The sidewalk and solid checks do not read the hull: they measure the body's full
## rectangle from the vehicle's pose.

const Junctions := preload("res://tests/_vehicle/junction_probe.gd")
const Driver := preload("res://tests/_vehicle/turn_driver_probe.gd")
const Fleet := preload("res://tests/_vehicle/turn_fleet_probe.gd")
const HullStandIn := preload("res://tests/_vehicle/hull_stand_in_probe.gd")
## A district whose turns have, both ways, roads with no parking on either, and kerb extensions.
const SEED := 365
## Cars and vans driving at once.
const EACH := 4
## Low speed, about 100 px/s: never faster than the first, and through the arc no slower on average
## than the second, px/s.
const LOW_SPEED := 120.0
const ARC_SPEED := 90.0
## "At the junction's corner": the body this near one (px).
const AT_CORNER := 10.0
## The control's roads (px across), and where its district stands, well away.
const NARROW := 200.0
const APART := Vector2(20_000.0, 0.0)


func describe() -> Dictionary:
	return {
		"name": "A car and a van can turn at every junction",
		"description": "Every shape of left and right turn in a district, driven by a real car "
			+ "and van: no sidewalk or kerb extension under the body, nothing solid touched. On a "
			+ "test-only stand-in hull until #360: shipped vehicles still stop at street seams.",
		"tags": ["vehicle", "district", "street", "turn", "car", "van"],
		"timeout": 290.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	Fleet.declare(s, EACH)


func run(t: TestContext) -> void:
	# The seed the district was really built from: the runner's `--seed=N` replaces the declared
	# one.
	var built := TestSetup.seed_override if TestSetup.seed_override != 0 else SEED
	var town := Junctions.read(t.world.district, built)
	var shapes := _shapes(t, town)
	if shapes.is_empty():
		return
	var jobs: Array = []
	var used := {}
	for shape: String in shapes:
		for kind: StringName in Fleet.KINDS:
			jobs.append(Fleet.job(town, _quietest(shapes[shape], used), kind))
	var control: Fleet.Job = await _control(t)
	if control == null:
		return
	if not t.require(await Fleet.board(t, EACH), "premise: the drivers are at their wheels"):
		return
	# Until #360 (see the header): without this they stop at the first seam between floor slabs.
	for kind: StringName in Fleet.KINDS:
		for n in EACH:
			HullStandIn.apply(t.vehicle(StringName("%s%d" % [kind, n])))
	await Fleet.drive(t, jobs + [control], EACH)
	for job: Fleet.Job in jobs:
		t.check(
			job.got.top_speed <= LOW_SPEED,
			"%s: at %.0f px/s" % [job.report(), job.got.top_speed],
		)
		t.check(job.got.arc_speed() >= ARC_SPEED, "too slow through the arc: %s" % job.report())
		t.check(job.got.clear > 0.0, "over a sidewalk or off the street: %s" % job.report())
		t.check(job.got.touched.is_empty(), "something solid touched: %s" % job.report())
		t.check(
			job.got.arrived and job.got.on_arm and job.got.askew < 5.0,
			"not through to the exit arm: %s" % job.report(),
		)
	var said := "the control, a van turning right between roads of 200 px, %s: " % control.report()
	t.check(control.got.start_clear > 0.0, said + "starts clear of the sidewalks")
	t.check(control.got.clear < 0.0, said + "touches a sidewalk")
	t.check(control.got.over_speed >= ARC_SPEED, said + "has driven up to speed before it does")
	t.check(control.got.over_gap <= AT_CORNER, said + "first touches at the junction's corner")


## One turn list per shape, `{ shape: [turns] }`; empty when a premise fails.
func _shapes(t: TestContext, town: Junctions.Town) -> Dictionary:
	var turns := Junctions.turns(town)
	var at := {}
	for turn: Junctions.Turn in turns:
		at[turn.junction] = at.get(turn.junction, 0) + 1
	var counts := at.values()
	if not t.require(
		turns.size() == 72 and counts.count(2) == 4 and counts.count(4) == 8
			and counts.count(8) == 4,
		"premise: two turns at each corner, four at each edge, eight at each inner junction "
			+ "(%d turns, %s)" % [turns.size(), counts],
	):
		return {}
	var shapes := {}
	var bare := {}
	var kerb := false
	for turn: Junctions.Turn in turns:
		var shape := Junctions.shape_of(turn)
		if not shapes.has(shape):
			shapes[shape] = []
		shapes[shape].append(turn)
		var sides := Array(turn.a_sides) + Array(turn.b_sides)
		if sides == ["walk", "walk", "walk", "walk"]:
			bare[turn.right] = true
		kerb = kerb or sides.has("kerb")
	if not t.require(
		bare.has(true) and bare.has(false),
		"premise: a right and a left turn between two roads with no parking",
	):
		return {}
	if not t.require(kerb, "premise: a turn by a kerb extension"):
		return {}
	return shapes


## Of `turns` of one shape, one at the junction least driven so far (`used`), so that more drive at
## once.
func _quietest(turns: Array, used: Dictionary) -> Junctions.Turn:
	var best: Junctions.Turn = turns[0]
	for turn: Junctions.Turn in turns:
		if used.get(turn.junction, 0) < used.get(best.junction, 0):
			best = turn
	used[best.junction] = used.get(best.junction, 0) + 1
	return best


## The control: a district of 200 px roads without parking, and a van's right turn at one of its
## inner junctions, from the road's middle into the road's middle on full lock, wholly on the road
## until the corner (no line the driver can plan from on the road clears it). Null when a premise
## fails.
func _control(t: TestContext) -> Fleet.Job:
	var widths: Array[float] = [NARROW, NARROW, NARROW, NARROW]
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", widths)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", widths)
	StaticLedger.override(WorldGenCurbConfig, &"enabled", false)
	var district := WorldGen.generate_district(SEED, "", APART, t.world)
	var town := Junctions.read(district, SEED)
	await t.frames(3)
	var wanted := Junctions.turns(town).filter(
		func(turn: Junctions.Turn) -> bool:
			return (
				turn.right
				and Array(turn.a_sides + turn.b_sides) == ["walk", "walk", "walk", "walk"]
			),
	)
	if not t.require(
		not wanted.is_empty() and wanted[0].area.size == Vector2(NARROW, NARROW),
		"premise: the control has a right turn between two roads of 200 px",
	):
		return null
	var tightest := Driver.tightest_radius(&"van")
	var line := Driver.build(wanted[0], Vector2.ZERO, tightest, tightest, 0.0)
	return Fleet.job(town, wanted[0], &"van", line)
