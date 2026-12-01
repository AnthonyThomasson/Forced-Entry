extends GameTest
## Interface 9: `NavWorld.rebake_now(done, steering_only)` re-bakes at once, moved or not. With
## nothing moved it still starts the planning bake in the call, the map taking it in on a later
## frame, when `done` is called. `steering_only` starts no planning bake: the steering region is
## re-baked in the call, where `done` is called too. A forced re-bake is taken in as a tick's is:
## the overlay follows it, and the re-baker's next ticks find nothing left to do.

const Lookup := preload("res://tests/_general/overlay_lookup_probe.gd")
## Where the shelf stands, and where it is shoved to: out of the way of the line across the arena.
const SHELF := Vector2(300, 150)
const ASIDE := Vector2(300, 80)
## Frames a piece moved by hand takes to move its twin.
const TWIN_FRAMES := 10


func describe() -> Dictionary:
	return {
		"name": "A forced re-bake bakes at once, moved or not",
		"description": "rebake_now bakes with nothing moved and calls done once it lands; "
			+ "steering_only re-bakes the steering region alone, in the call; after it the "
			+ "overlay shows the new holes and no tick bakes again.",
		"tags": ["navigation", "bake", "rebake", "furniture", "overlay"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 300))
	s.switch(&"nav.rebake", false)
	s.show_overlays(["show_nav_holes"])
	s.object(&"shelf", "bookshelf", SHELF)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav: NavWorld = t.world.match_handle.nav
	if not t.require(not nav.updater.enabled, "premise: the nav.rebake switch left the ticks off"):
		return
	await _check_nothing_moved(t, nav)
	_check_steering_only(t, nav)
	await _check_taken_in_as_a_tick(t, nav)


## Nothing moved since the first bake, and the re-baker is off.
func _check_nothing_moved(t: TestContext, nav: NavWorld) -> void:
	var before := NavPlan.polygon_of(nav.region)
	var started := NavBake.started_total
	var landed := [false]
	var bakes := nav.rebake_now(func() -> void: landed[0] = true)
	t.expect_eq(bakes.size(), 1, "a lone house's one planning bake is handed back")
	t.expect_eq(NavBake.started_total, started + 1, "and its thread starts in the call")
	t.check(NavPlan.polygon_of(nav.region) == before, "the map has not changed as it returns")
	t.check(not landed[0], "and done has not been called yet")
	if not t.require(await t.until(func() -> bool: return landed[0], 5.0), "done is called"):
		return
	t.check(NavPlan.polygon_of(nav.region) != before, "the region holds the new polygon by then")


## The steering map alone.
func _check_steering_only(t: TestContext, nav: NavWorld) -> void:
	var steering := NavBuilder.steering_region(nav.region)
	var planning := NavPlan.polygon_of(nav.region)
	var held := NavPlan.polygon_of(steering)
	var started := NavBake.started_total
	var done := [false]
	var bakes := nav.rebake_now(func() -> void: done[0] = true, true)
	t.expect_eq(bakes.size(), 0, "steering only hands back no planning bake")
	t.expect_eq(NavBake.started_total, started, "and starts none")
	t.check(NavPlan.polygon_of(nav.region) == planning, "the planning map is left alone")
	t.check(NavPlan.polygon_of(steering) != held, "the steering region is re-baked in the call")
	t.check(done[0], "where done is called too")


## A shelf shoved aside, re-baked by force: the way straightens, the overlay moves with the hole,
## and the re-baker, switched on, has nothing to bake.
func _check_taken_in_as_a_tick(t: TestContext, nav: NavWorld) -> void:
	var around := _across(nav)
	t.check(
		around > 495.0,
		"premise: the way detours round the shelf (%.1f px; 480 straight)" % around,
	)
	var shelf: Node2D = t.object(&"shelf")
	shelf.global_position = ASIDE
	await t.frames(TWIN_FRAMES)
	var landed := [false]
	nav.rebake_now(func() -> void: landed[0] = true)
	nav.updater.enabled = true
	var overlay := Lookup.named(nav, "NavDebug")
	var holes: Array = overlay.get("_holes")
	t.expect_eq(holes.size(), 1, "premise: the shelf is the one hole")
	t.check(
		_centre(holes[0]).distance_to(ASIDE) < 5.0,
		"the overlay shows the hole where the shelf stands (%s)" % _centre(holes[0]),
	)
	if not t.require(await t.until(func() -> bool: return landed[0], 5.0), "the bake lands"):
		return
	t.check(
		await t.until(func() -> bool: return _across(nav) < 481.0, 2.0),
		"the way straightens (%.1f px)" % _across(nav),
	)
	var started := NavBake.started_total
	var planning := NavPlan.polygon_of(nav.region)
	var steering := NavPlan.polygon_of(NavBuilder.steering_region(nav.region))
	await t.seconds(nav.updater.interval * 3.0)
	t.expect_eq(NavBake.started_total, started, "the ticks that follow start no planning bake")
	t.check(
		NavPlan.polygon_of(nav.region) == planning
		and NavPlan.polygon_of(NavBuilder.steering_region(nav.region)) == steering,
		"and re-bake neither map",
	)


## The navigated length of the way straight across the arena.
func _across(nav: NavWorld) -> float:
	var map := nav.region.get_navigation_map()
	return NavBuilder.path_length(NavBuilder.route(map, Vector2(60, 150), Vector2(540, 150)))


## Where a hole is: the mean of its points.
func _centre(hole: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in hole:
		sum += p
	return sum / float(hole.size())
