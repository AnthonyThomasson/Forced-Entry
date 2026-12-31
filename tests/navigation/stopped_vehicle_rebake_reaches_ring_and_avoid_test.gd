extends GameTest
## Issue #346 rule 6: a re-bake, by the re-baker's tick or by `NavWorld.rebake_now`, carves a
## stopped vehicle from the district's planning ring and from the avoid maps, and opens both again
## where it stood. The maps are read raw (`NavPlan.closest`): `NavBuilder.snap` answers a point in
## the ring from the ring.

const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 7
## How far (px) out from the match building's rooms the car is parked, to its middle.
const OUT := 90.0
## A vehicle's middle is carved at least this far (px) from the floor, and floor within `ON_FLOOR`.
const CARVED_BY := 45.0
const ON_FLOOR := 4.0
## How long (sim s) a re-bake may take to land.
const WAIT := 12.0


func describe() -> Dictionary:
	return {
		"name": "A re-bake carves a stopped vehicle from the ring and the avoid maps",
		"description": "A car in the match building's ring is moved: the re-baker's tick, then a "
			+ "forced re-bake, carve it from the planning ring and the avoid maps where it stands "
			+ "and open them where it stood.",
		"tags": ["navigation", "district", "vehicle", "rebake", "avoid"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", true)
	s.vehicle(&"car", &"car", Vector2(-600, 0))


func run(t: TestContext) -> void:
	await t.seconds(2.0)
	var nav: NavWorld = t.world.match_handle.nav
	var map := NavWorld.map_of(t.world)
	var ring := NavRing.map_of(map)
	if not t.require(ring.is_valid() and NavBuilder.ready(ring), "premise: the ring is baked"):
		return
	var spots := _spots(t)
	var open := func(at: Vector2) -> bool: return _open(map, at) and _open(ring, at)
	if not t.require(spots.all(open), "premise: both spots are floor, in the ring (%s)" % [spots]):
		return
	var car := t.vehicle(&"car") as Node2D
	await VehicleRide.move_vehicle(t, car, spots[0], 0.0)
	if not t.require(
		await t.until(func(): return _carved(map, spots[0]), WAIT), "parked at the first spot",
	):
		return
	var kept := NavBuilder.avoid_map(nav.region, "kept", [])
	if not t.require(await t.until(func(): return NavBuilder.ready(kept), WAIT), "an avoid map"):
		return

	await VehicleRide.move_vehicle(t, car, spots[1], 0.0)
	await _check(t, "after the re-baker's tick", spots[1], spots[0])

	nav.updater.timer.stop()  # only the forced re-bake runs
	await t.until(func() -> bool: return not nav.updater.busy(), WAIT)
	await VehicleRide.move_vehicle(t, car, spots[0], 0.0)
	await t.seconds(1.2)  # it has stood `stop_time`
	var told := [0]
	nav.rebake_now(func() -> void: told[0] += 1)
	if not t.require(await t.until(func(): return told[0] > 0, WAIT), "the forced re-bake lands"):
		return
	await _check(t, "after a forced re-bake", spots[0], spots[1])


## The ring, the avoid map made before the move and one made after it all carve `now` and have floor
## at `left`.
func _check(t: TestContext, when: String, now: Vector2, left: Vector2) -> void:
	var nav: NavWorld = t.world.match_handle.nav
	var ring := NavRing.map_of(NavWorld.map_of(t.world))
	var follows := func(map: RID) -> bool: return _carved(map, now) and _open(map, left)
	t.check(await t.until(follows.bind(ring), WAIT), "%s: the ring follows the car" % when)
	var asked := func() -> bool:
		return follows.call(NavBuilder.avoid_map(nav.region, "kept", []))
	t.check(await t.until(asked, WAIT), "%s: an avoid map made before follows it" % when)
	var fresh := NavBuilder.avoid_map(nav.region, "made %s" % when, [])
	if not t.require(await t.until(func(): return NavBuilder.ready(fresh), WAIT), "a new one"):
		return
	t.check(follows.call(fresh), "%s: an avoid map made after carves it too" % when)


func _gap(map: RID, point: Vector2) -> float:
	return NavPlan.closest(map, point).distance_to(point)


func _carved(map: RID, point: Vector2) -> bool:
	return NavBuilder.ready(map) and _gap(map, point) > CARVED_BY


func _open(map: RID, point: Vector2) -> bool:
	return NavBuilder.ready(map) and _gap(map, point) < ON_FLOOR


## A spot on the street to the north of the match building and one to the south, both in the part
## of the ring queries are answered from.
func _spots(t: TestContext) -> Array:
	var handle: MatchHandle = t.world.match_handle
	var covered := NavRing.covered(
		NavRing.rect_of(handle.rooms, WorldGen.district_bounds(handle.district)),
	)
	var building := WorldGen.bounds(handle.rooms)
	var middle := building.get_center().x
	var out := [
		Vector2(middle, building.position.y - OUT), Vector2(middle, building.end.y + OUT),
	]
	t.require(out.all(covered.has_point), "premise: both lie in the ring (%s)" % covered)
	return out
