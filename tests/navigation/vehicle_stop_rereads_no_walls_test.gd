extends GameTest
## Issue #346 rule 7: in a district, a vehicle stopping or leaving re-reads no tower's walls
## (`NavSource.wall_reads` counts every read of walls off the twins): a car parked on the street is
## shoved off and rolls to a stop, its hole leaving one place and appearing at another, with no
## wall read by any tick, planning gather or steering tile. A character's hole that moves in the
## same tick as the car's still has its own walls read, and not one more for the car.

const Floor := preload("res://tests/_navigation/vehicle_floor_probe.gd")
const PlanProbe := preload("res://tests/_general/plan_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 7
## The clear floor (px) looked for: room for the car to roll along x.
const CLEAR := Vector2(800, 280)
## The step (px) between the points the floor is probed at, coarse for the search's sake.
const PROBE := 70.0
## The shove, an impulse that rolls a car about its own length and more.
const SHOVE := 100_000.0
## How far (px) a piece is shoved for the premise: well past the re-baker's move threshold.
const MOVE_BY := 40.0
## How long (sim s) the re-baker may take to be done with a change.
const WAIT := 12.0
## How far (px) from the car's ground the bystander stands, so no tile is due from both.
const APART := 1600.0
## The bystander's step (px): its hole leaves one place and appears at another.
const STEP := 80.0
## The bystander's and the car's changes are made at least this long (s) before the next tick.
const AHEAD := 0.4


func describe() -> Dictionary:
	return {
		"name": "A vehicle stopping or leaving re-reads no walls",
		"description": "A car on a district street is shoved off and comes to rest: its hole "
			+ "moves with it and no tower's walls are read for it, alone or in the same re-bake as "
			+ "a bystander's.",
		"tags": ["navigation", "district", "vehicle", "rebake"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", true)
	s.vehicle(&"car", &"car", Vector2(-600, 0))
	s.actor(&"bystander", &"puppet", Vector2(600, 0))


func run(t: TestContext) -> void:
	await t.seconds(2.0)
	var car := t.vehicle(&"car") as Node2D
	var nav: NavWorld = t.world.match_handle.nav
	var spot := _clear_spot(t)
	if not t.require(spot != Vector2.INF, "premise: the district has a clear stretch of floor"):
		return
	var start := spot - Vector2(CLEAR.x * 0.5 - 140.0, 0.0)
	await VehicleRide.move_vehicle(t, car, start, 0.0)
	if not t.require(await t.until(func(): return Floor.carved(t, start), WAIT), "parked: carved"):
		return
	await _idle(t)

	var reads := NavSource.wall_reads
	Knockback.push(car, Vector2(SHOVE, 0.0))
	t.check(
		await t.until(func(): return Floor.open(t, start), WAIT), "it left: its hole has gone",
	)
	if not t.require(await t.until(func(): return car.still_for() > 1.0, WAIT), "it stops again"):
		return
	var there := car.global_position
	var rolled := there.distance_to(start)
	t.require(rolled > 150.0, "premise: it rolled well away (%.0f px)" % rolled)
	t.check(await t.until(func(): return Floor.carved(t, there), WAIT), "carved where it stopped")
	await _idle(t)
	t.expect_eq(NavSource.wall_reads - reads, 0, "walls read while it left and stopped")
	t.check(nav.stopped_vehicles()["outlines"].size() == 1, "it is the one vehicle listed")

	await _with_a_bystander(t, car, start)

	# The count does move when furniture is what moved, so the nought above says something.
	var piece := _free_piece(t)
	if not t.require(piece != null, "premise: the district has a free piece"):
		return
	reads = NavSource.wall_reads
	TwinSpace.leader_of(piece).global_position += PlanSpace.lift(Vector2(MOVE_BY, 0.0))
	piece.global_position += Vector2(MOVE_BY, 0.0)
	t.check(
		await t.until(func(): return NavSource.wall_reads > reads, WAIT),
		"premise: a shoved piece's walls are read",
	)


## The bystander steps aside alone, then steps back in the same tick as the car is put back at
## `start`: both changes read the same walls.
func _with_a_bystander(t: TestContext, car: Node2D, start: Vector2) -> void:
	var bystander := t.actor(&"bystander")
	var away := _clear_spot(t, start)
	if not t.require(away != Vector2.INF, "premise: a second stretch of floor, well away"):
		return
	bystander.global_position = away
	await _idle(t)
	var steering := NavBuilder.steering_map(NavWorld.map_of(t.world))
	var aside := away + Vector2(STEP, 0.0)
	var alone := await _reads_of(t, func(): bystander.global_position = aside)
	t.require(_off_floor(steering, aside), "premise: the bystander's hole moved with it")
	var both := await _reads_of(t, func():
		bystander.global_position = away
		car.global_position = start
	)
	t.require(_off_floor(steering, away), "premise: the bystander's hole moved back")
	t.check(Floor.carved(t, start), "the car's hole moved in that tick too")
	t.expect_eq(both, alone, "walls read for the bystander's step, with the car moved as well")


## How many walls are read for `change`, made just after a tick so that the next one sees it whole.
func _reads_of(t: TestContext, change: Callable) -> int:
	var updater: Node = t.world.match_handle.nav.updater
	await t.until(
		func() -> bool: return not updater.busy() and updater.timer.time_left > AHEAD, WAIT,
	)
	var before := NavSource.wall_reads
	change.call()
	await _idle(t)
	return NavSource.wall_reads - before


func _off_floor(map: RID, point: Vector2) -> bool:
	return NavBuilder.snap(map, point).distance_to(point) > Floor.ON_FLOOR


## Wait until the re-baker has had two ticks' worth with nothing left under way.
func _idle(t: TestContext) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	var updater := nav.updater
	await t.seconds(2.0)
	await t.until(func() -> bool: return not updater.busy(), WAIT)
	await t.seconds(1.0)


## The centre of a stretch of floor `CLEAR` big on the planning map, on the street in front of the
## district's buildings, `APART` or more from `other`; `Vector2.INF` when none is found.
func _clear_spot(t: TestContext, other := Vector2.INF) -> Vector2:
	var map := NavWorld.map_of(t.world)
	var bounds := WorldGen.district_bounds(t.world.district)
	var y := bounds.position.y + CLEAR.y
	while y < bounds.end.y - CLEAR.y:
		var x := bounds.position.x + CLEAR.x
		while x < bounds.end.x - CLEAR.x:
			var far := other == Vector2.INF or other.distance_to(Vector2(x, y)) >= APART
			if far and _all_floor(map, Rect2(Vector2(x, y) - CLEAR * 0.5, CLEAR)):
				return Vector2(x, y)
			x += PROBE * 3.0
		y += PROBE * 2.0
	return Vector2.INF


func _all_floor(map: RID, area: Rect2) -> bool:
	var at := area.position
	while at.y <= area.end.y:
		at.x = area.position.x
		while at.x <= area.end.x:
			if NavBuilder.snap(map, at).distance_to(at) > 2.0:
				return false
			at.x += PROBE
		at.y += PROBE
	return true


## A piece of the district with a free 3D body, frozen there so only the shove moves it.
func _free_piece(t: TestContext) -> Node2D:
	for body in PlanProbe.pieces_under(t.world.district):
		var lead := TwinSpace.leader_of(body)
		if lead != null:
			lead.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			lead.freeze = true
			return body
	return null
