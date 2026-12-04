extends GameTest
## The district's planning ring is re-baked with its planning map (#182): a piece of furniture
## shoved in the match building is carved out of both, from the same updater tick, so the ring's
## answers go on matching the district map's. A point where the piece stood is floor again on
## both, and a point where it stands now is off the floor on both.

const PlanProbe := preload("res://tests/_general/plan_probe.gd")
const SEED := 7
const SHOVE := Vector2(0, 130)
## How near (px) the ring's snap is to the district map's.
const SAME := 3.0
## How long (sim s) a re-bake may take to land: the bake runs on the server's worker thread in real
## time, and a headless run's frames are far shorter than that.
const WAIT := 12.0


func describe() -> Dictionary:
	return {
		"name": "A district's planning ring is re-baked with its planning map",
		"description": "A chair in the match building is shoved; the ring and the district map "
			+ "both carve it where it now stands and both free the floor it left.",
		"tags": ["navigation", "district", "rebake"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	# A spot under the shoved chair lies as far from the floor either side of it, and which side a
	# map takes hangs on how its floor is cut: held to seed 7's district without loading zones.
	s.switch(&"worldgen.loading", false)
	s.switch(&"nav.rebake", true)
	# Bare: what stands on or in the shoved piece (items, D20, D21) falls where it stood.
	s.switch(&"worldgen.items", false)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var region: NavigationRegion3D = t.world.match_handle.nav.region
	var map := region.get_navigation_map()
	var small := NavRing.region_of(region)
	if not t.require(small != null and NavBuilder.ready(map), "premise: the ring is baked"):
		return
	var piece := _solid_piece(t)
	if not t.require(piece != null, "premise: the match building has a solid piece"):
		return
	var old_spot := piece.global_position
	var new_spot := old_spot + SHOVE
	if not t.require(
		NavRing.map_for(map, [old_spot, new_spot]) == NavRing.map_of(map),
		"premise: both spots are inside the ring",
	):
		return
	var held_planning := NavPlan.polygon_of(region)
	var held_ring := NavPlan.polygon_of(small)
	var held := _iterations(map)
	piece.global_position = new_spot
	t.check(
		await t.until(func() -> bool: return NavPlan.polygon_of(region) != held_planning, WAIT),
		"the planning region is re-baked after the shove",
	)
	t.check(
		await t.until(func() -> bool: return NavPlan.polygon_of(small) != held_ring, WAIT),
		"the ring is re-baked after the shove",
	)
	# Both maps take the new meshes in: each builds its iteration on a worker thread, so the wait
	# is for the iteration to move on, not for a time.
	if not t.require(
		await t.until(func() -> bool: return _both_moved(map, held), WAIT),
		"both maps take the re-baked meshes in",
	):
		return
	_check_snaps(t, map, old_spot, new_spot)


## The district map's iteration id and its ring map's.
func _iterations(map: RID) -> Array:
	return [
		NavPlan.iteration(map),
		NavPlan.iteration(NavRing.map_of(map)),
	]


## Whether both maps' iterations differ from `held`.
func _both_moved(map: RID, held: Array) -> bool:
	var now := _iterations(map)
	return now[0] != held[0] and now[1] != held[1]


## The ring snaps both spots as the district map does, and the floor the piece left is floor.
func _check_snaps(t: TestContext, map: RID, old_spot: Vector2, new_spot: Vector2) -> void:
	for spot in [old_spot, new_spot]:
		t.check(
			NavBuilder.snap(
				map,
				spot,
			).distance_to(NavPlan.closest(map, spot))
				<= SAME,
			"%s: the ring snaps it as the district map does" % str(spot.round()),
		)
	t.check(
		NavBuilder.snap(map, old_spot).distance_to(old_spot) <= SAME,
		"the floor the piece left is floor again",
	)


## A furniture piece of the match building that carves a hole: a solid piece.
func _solid_piece(t: TestContext) -> Node2D:
	for body in PlanProbe.pieces_under(t.world.house):
		if body.solid:
			return body
	return null
