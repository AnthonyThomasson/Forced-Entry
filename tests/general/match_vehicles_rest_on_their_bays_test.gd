extends GameTest
## #346 meets V13 (#360): the vehicles a match parks in a district stand asleep on their wheels'
## suspension, on the floors of their bays, and do no per-frame work: nothing wakes, settles or
## bounces from the build on, no nav re-bake follows and their outlines are not read again.
##
## Each match is built in a world of its own (`MainProbe.viewport`), one at a time.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const District := preload("res://tests/_worldgen/district_probe.gd")
const SEEDS := [7, 135]
## More than any district has bays.
const ALL := 10_000
## How long (s) a built district goes on re-baking for its own reasons (with no vehicle in it, three
## times in its first 2 s), and how long its vehicles are watched after that.
const START_UP := 4.0
const WATCH := 5.0


func describe() -> Dictionary:
	return {
		"name": "A match's parked vehicles sleep on their suspension",
		"description": "District matches with every bay taken: each car and van is asleep on its "
			+ "floor, idle and still, and no nav re-bake follows.",
		"tags": ["setup", "match", "vehicle", "parking", "district", "suspension", "sleep", "perf"],
		"timeout": 300.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()
	s.switch(&"nav.rebake", true)


func run(t: TestContext) -> void:
	for match_seed: int in SEEDS:
		await _district(t, match_seed)


func _district(t: TestContext, match_seed: int) -> void:
	var world := Node2D.new()
	MainProbe.viewport(t).add_child(world)
	var awake := [0]
	var count := _count_awake.bind(world, awake)
	t.world.get_tree().physics_frame.connect(count)
	var handle: MatchHandle = await MatchBuilder.build(MatchBuilder.spec({
		"seed": match_seed, "vehicles": ALL, "civilians": 0,
		"defenders": { "count": 0 }, "invaders": { "count": 0 },
	}), world)
	var vehicles := handle.vehicles()
	var what := "seed %d, %d vehicles" % [match_seed, vehicles.size()]
	if not t.require(vehicles.size() > 20, "premise: %s" % what):
		t.world.get_tree().physics_frame.disconnect(count)
		return
	var nav := handle.nav
	await t.seconds(START_UP)
	await _watch(t, what, nav, vehicles)
	t.world.get_tree().physics_frame.disconnect(count)
	t.expect_eq(awake[0], 0, "%s: frames any was awake from the build on" % what)
	_on_their_floors(t, what, handle.district, vehicles)
	world.get_parent().queue_free()
	await t.frames(3)


## Add to `awake[0]` each vehicle under `world` whose 3D body is awake this frame.
func _count_awake(world: Node, awake: Array) -> void:
	for v: Node in world.get_tree().get_nodes_in_group(&"vehicles"):
		if world.is_ancestor_of(v) and TwinSpace.leader_of(v) != null:
			awake[0] += 0 if Street.asleep(v) else 1


## `WATCH` s of the district's `vehicles` doing nothing at all.
func _watch(t: TestContext, what: String, nav: NavWorld, vehicles: Array) -> void:
	var bakes := [0]
	var count := func() -> void: bakes[0] += 1
	nav.updater.rebaked.connect(count)
	var listed: Dictionary = nav.stopped_vehicles()
	var version: int = listed["version"]
	t.expect_eq(listed["outlines"].size(), vehicles.size(), "%s: all listed as stopped" % what)
	var reads := NavVehicles.reads
	var heights := vehicles.map(Street.height)
	var working := 0
	var moved := 0.0
	for _frame in int(WATCH * 60):
		await t.frames(1)
		for i in vehicles.size():
			var v: Node2D = vehicles[i]
			working += 1 if v.is_physics_processing() else 0
			moved = maxf(moved, absf(Street.height(v) - heights[i]))
	nav.updater.rebaked.disconnect(count)
	t.expect_eq(working, 0, "%s: frames any did per-frame work" % what)
	t.check(moved <= 0.01, "%s: none bounces (%.3f px)" % [what, moved])
	t.expect_eq(bakes[0], 0, "%s: re-bakes" % what)
	t.expect_eq(nav.stopped_vehicles()["version"], version, "%s: the version" % what)
	t.expect_eq(NavVehicles.reads, reads, "%s: reads of their outlines" % what)


## Every wheel stands on the district's floor under it (the sidewalk's, level with the ground, or a
## road's or a lot's, a kerb below), and each body rides at the height those floors lie.
func _on_their_floors(t: TestContext, what: String, district: Node2D, vehicles: Array) -> void:
	var off: Array = []
	var streets := DistrictReads.get_district_street(district)
	for v: Node2D in vehicles:
		var suspension := Street.suspension(v)
		var felt: PackedFloat64Array = suspension.get(&"ground")
		var touching: Array = suspension.get(&"touching")
		var floors := Street.wheels(v.get("kind"), v.global_rotation).map(
				func(wheel: Vector2) -> float: return _floor_at(streets, v.global_position + wheel))
		var mean := 0.0
		for k in 4:
			if not touching[k] or absf(felt[k] - floors[k]) > 0.1:
				off.append("%s wheel %d on %.2f, floor at %.2f" % [v.name, k, felt[k], floors[k]])
			mean += floors[k] * 0.25
		if absf(Street.height(v) - mean) > 0.4:
			off.append("%s stands at %.2f over floors at %.2f" % [v.name, Street.height(v), mean])
	t.expect_eq(off, [], "%s: on their floors" % what)


## The height (px) of the district's floor at `at`, read off its street pieces `streets`.
func _floor_at(streets: Array, at: Vector2) -> float:
	var piece := District.piece_at(streets, at)
	return Street.PAVEMENT if piece.is_empty() or piece["kind"] == "sidewalk" else Street.ROAD
