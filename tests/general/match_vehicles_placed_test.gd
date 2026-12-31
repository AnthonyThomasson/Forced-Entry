extends GameTest
## Issue #346 rules 1 to 5 and 10 (`docs/vehicles.md`, parked vehicles of a match): a match asks for
## vehicles (the spec's `vehicles`, Main's `run.parked_vehicles`) and they are parked in the
## district's bays, one a bay at its `center`, nose along `facing`, never in a loading zone, vans in
## large bays only (two large bays in three), painted from the spec's colours, all drawn from the
## seed alone. None is asked for by default, and asking for some shifts no other draw. They stand
## before the first nav bake, which carves them out of the planning, steering and ring maps with no
## re-bake; their textures are drawn while the match is built; they go with the match's world.
##
## Each match is built in a world of its own (`MainProbe.viewport`), one at a time.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const VehicleMesh := preload("res://scenes/vehicle/art/vehicle_mesh.gd")
const SEEDS := [3, 7, 135]
const HOUSE_SEED := 2
## The spec's numbers (not the code's).
const VAN_SHARE := 2.0 / 3.0
const CAR_COMMON := ["d1d1c7", "9b9ea3", "3a3c40", "1c1d20"]
const CAR_RARE := ["9e211f", "26365c", "2f4a3a", "a08c68"]
const VAN_PAINTS := ["d1d1c7", "9b9ea3", "3a3c40", "b98d2a"]
## More than any district has bays.
const ALL := 10_000
## How far (px) the nearest floor is at the least from a carved vehicle's centre, and at the most
## from a point of open floor (`tests/_navigation/vehicle_floor_probe.gd`).
const CARVED_BY := 45.0
const ON_FLOOR := 4.0
## A civilian this far (px) from every vehicle had no reason to start anywhere else.
const WELL_CLEAR := 80.0

## What the game's log was told (`GameLog.listener`).
var _said: Array[String] = []


func describe() -> Dictionary:
	return {
		"name": "A match parks its vehicles in the district's bays",
		"description": "Matches over several seeds and a lone house: count, seed, kinds, bays and "
			+ "paint, loading zones empty, none by default, no other draw shifted, carved by the "
			+ "first bake, textures drawn at build, gone with the world.",
		"tags": ["setup", "match", "vehicle", "parking", "district", "navigation"],
		"timeout": 400.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()
	s.von_down()


func run(t: TestContext) -> void:
	StaticLedger.override(GameLog, &"listener", func(line: String) -> void: _said.append(line))
	_check_defaults(t)
	if not await _check_bays_and_seeds(t):
		return
	await _check_shares(t)
	await _check_lone_house(t)
	await _check_first_bake(t)
	await _check_unshifted(t)
	await _check_main(t)


## Build the match of `overrides` in a world of its own: `{ viewport, handle }`.
func _build(t: TestContext, overrides: Dictionary) -> Dictionary:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	var spec := MatchBuilder.spec({
		"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 0,
	}.merged(overrides, true))
	var handle: MatchHandle = await MatchBuilder.build(spec, world)
	return { "viewport": viewport, "handle": handle }


func _free(t: TestContext, built: Dictionary) -> void:
	(built["viewport"] as Node).queue_free()
	await t.frames(3)


## The lines logged since `_said` was cleared that hold `part`.
func _lines(part: String) -> Array:
	return _said.filter(func(line: String) -> bool: return line.contains(part))


## Each vehicle as `[kind, position, rotation, paint]`.
func _records(handle: MatchHandle) -> Array:
	return handle.vehicles().map(
		func(v: Node2D) -> Array:
			return [
				v.get("kind"), v.global_position.round(), snappedf(v.global_rotation, 0.01),
				(v.get("color") as Color).to_html(false),
			],
	)


func _usable(handle: MatchHandle) -> Array:
	return DistrictReads.get_bays(handle.district).filter(
		func(b: Dictionary) -> bool: return b["kind"] != "loading",
	)


func _loading(handle: MatchHandle) -> Array:
	return DistrictReads.get_bays(handle.district).filter(
		func(b: Dictionary) -> bool: return b["kind"] == "loading",
	)


func _check_defaults(t: TestContext) -> void:
	t.expect_eq(MatchBuilder.spec()["vehicles"], 0, "a match spec asks for no vehicle by default")
	t.expect_eq(MainRun.new().parked_vehicles, 0, "nor does Main's run")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var next := MatchBuilder.random_spec(
		rng, MatchBuilder.spec({ "vehicles": 7 }), { "defenders": 1, "invaders": 1 },
	)
	t.expect_eq(next["vehicles"], 7, "an endless run's next match keeps the count")


## Count, one a bay, fit, paint, loading zones empty, and the seed reproducing all of it.
func _check_bays_and_seeds(t: TestContext) -> bool:
	var seen: Array = []
	var followed: Array = []
	for i in SEEDS.size():
		_said.clear()
		var built := await _build(t, { "seed": SEEDS[i], "vehicles": 20, "wait_nav": false })
		var handle: MatchHandle = built["handle"]
		t.expect_eq(_lines("left out"), [], "with bays to spare nothing is logged as left out")
		if not t.require(handle.vehicles().size() == 20,
				"seed %d: 20 vehicles (got %d)" % [SEEDS[i], handle.vehicles().size()]):
			return false
		_check_parked(t, handle, "seed %d" % SEEDS[i])
		# Were the bays drawn in another order, the check below could never fail.
		if not t.require(_takes_first_pick(handle, SEEDS[i] ^ MatchVehicles.VEHICLE_SEED_SALT),
				"premise: the first car parked is the first draw of its own stream"):
			return false
		followed.append(_takes_first_pick(handle, SEEDS[i]))
		seen.append(_records(handle))
		await _free(t, built)
	var again := await _build(t, { "seed": SEEDS[0], "vehicles": 20, "wait_nav": false })
	t.check(_records(again["handle"]) == seen[0], "a seed reproduces bays, kinds and paints")
	t.check(seen[1] != seen[0], "another seed parks otherwise")
	t.check(followed.has(false), "the bays are not drawn from the match seed's own stream")
	await _free(t, again)
	return true


## Whether the first vehicle parked in `handle` stands in the bay that the first draw of the stream
## seeded `from` picks. With the match seed itself (the placement's stream) it must not.
func _takes_first_pick(handle: MatchHandle, from: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	var usable := _usable(handle)
	var bay: Dictionary = usable[rng.randi_range(0, usable.size() - 1)]
	return (handle.vehicles()[0] as Node2D).global_position.distance_to(bay["center"]) < 1.0


## Every vehicle of `handle` stands in a bay of its own, fits it and wears its kind's paint.
func _check_parked(t: TestContext, handle: MatchHandle, at: String) -> void:
	var taken := {}
	var bad: Array = []
	var usable := _usable(handle)
	var zones := _loading(handle)
	for v: Node2D in handle.vehicles():
		var found := usable.filter(
			func(b: Dictionary) -> bool: return v.global_position.distance_to(b["center"]) < 1.0,
		)
		var kind: StringName = v.get("kind")
		var paint := (v.get("color") as Color).to_html(false)
		var name := "%s at %s" % [kind, v.global_position.round()]
		if found.size() != 1:
			bad.append("%s stands in no one bay" % name)
			continue
		var bay: Dictionary = found[0]
		taken[bay["center"]] = true
		if absf(angle_difference(v.global_rotation, (bay["facing"] as Vector2).angle())) > 0.01:
			bad.append("%s is not nose along its bay's facing" % name)
		if kind == &"van" and bay["variant"] != "large":
			bad.append("%s is a van in a %s bay" % [name, bay["variant"]])
		for p: Vector2 in Bays.hull(v):
			if not _inside(bay["corners"], p):
				bad.append("%s sticks out of its bay at %s" % [name, p.round()])
				break
		var paints: Array = VAN_PAINTS if kind == &"van" else CAR_COMMON + CAR_RARE
		if not paint in paints:
			bad.append("%s wears %s" % [name, paint])
		for zone: Dictionary in zones:
			if Bays.box(v).intersects((zone["rect"] as Rect2).grow(-0.5)):
				bad.append("%s stands on a loading zone" % name)
	t.expect_eq(bad, [], "%s: every vehicle parked by the rules" % at)
	t.expect_eq(taken.size(), handle.vehicles().size(), "%s: one vehicle a bay" % at)
	t.check(not zones.is_empty(), "%s: premise: the district has loading zones" % at)


func _inside(corners: PackedVector2Array, p: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(p, corners):
		return true
	for i in corners.size():
		var next: Vector2 = corners[(i + 1) % corners.size()]
		if Geometry2D.get_closest_point_to_segment(p, corners[i], next).distance_to(p) < 0.5:
			return true
	return false


## Every bay filled (more asked than there are), and the van and paint shares over three seeds.
func _check_shares(t: TestContext) -> void:
	var tally := { "large": 0, "vans": 0, "car": {}, "van": {} }
	for seed_value: int in SEEDS:
		_said.clear()
		var built := await _build(t, { "seed": seed_value, "vehicles": ALL, "wait_nav": false })
		var handle: MatchHandle = built["handle"]
		var usable := _usable(handle).size()
		t.expect_eq(handle.vehicles().size(), usable,
				"seed %d: asked for too many, every usable bay is filled" % seed_value)
		t.expect_eq(_lines("left out"),
				["Only %d bays: %d vehicles left out" % [usable, ALL - usable]],
				"seed %d: how many were left out is logged" % seed_value)
		_check_parked(t, handle, "seed %d, full" % seed_value)
		_count_in(handle, tally)
		await _free(t, built)
	_judge_shares(t, tally)
	await _check_share_tunable(t)


func _large(handle: MatchHandle) -> int:
	return _usable(handle).filter(
		func(b: Dictionary) -> bool: return b["variant"] == "large",
	).size()


func _vans(handle: MatchHandle) -> int:
	return handle.vehicles().filter(func(v: Node) -> bool: return v.get("kind") == &"van").size()


func _count_in(handle: MatchHandle, tally: Dictionary) -> void:
	tally["large"] += _large(handle)
	tally["vans"] += _vans(handle)
	for v: Node2D in handle.vehicles():
		var paint := (v.get("color") as Color).to_html(false)
		var into: Dictionary = tally[String(v.get("kind"))]
		into[paint] = int(into.get(paint, 0)) + 1


func _judge_shares(t: TestContext, tally: Dictionary) -> void:
	if not t.require(tally["large"] >= 20, "premise: large bays to judge (%d)" % tally["large"]):
		return
	var share: float = float(tally["vans"]) / float(tally["large"])
	t.check(absf(share - VAN_SHARE) < 0.18, "two large bays in three take a van (%.2f)" % share)
	var cars: Dictionary = tally["car"]
	for common: String in CAR_COMMON:
		t.check(CAR_RARE.all(
				func(p: String) -> bool: return cars.has(p) and int(cars.get(common, 0)) > cars[p]),
				"cars: %s is commoner than each rare paint, all worn (%s)" % [common, cars])
	var vans: Dictionary = tally["van"]
	var white := int(vans.get(VAN_PAINTS[0], 0))
	t.check(VAN_PAINTS.slice(1).all(
			func(p: String) -> bool: return int(vans.get(p, 0)) < white),
			"vans are white most often (%s)" % vans)


## The share is a tunable.
func _check_share_tunable(t: TestContext) -> void:
	StaticLedger.override(MatchVehicles, &"van_share", 1.0)
	var built := await _build(t, { "seed": SEEDS[0], "vehicles": ALL, "wait_nav": false })
	var handle: MatchHandle = built["handle"]
	t.expect_eq(_vans(handle), _large(handle), "with a van share of 1 every large bay takes a van")
	await _free(t, built)
	StaticLedger.override(MatchVehicles, &"van_share", VAN_SHARE)


## A lone house has no bays: none is parked.
func _check_lone_house(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var house := WorldGen.generate(HOUSE_SEED, "", Vector2(600, 800), viewport)
	var world := Node2D.new()
	viewport.add_child(world)
	var spec := MatchBuilder.spec({
		"house": house, "vehicles": 5, "civilians": 0,
		"defenders": { "count": 0 }, "invaders": { "count": 0 },
	})
	_said.clear()
	var handle: MatchHandle = await MatchBuilder.build(spec, world)
	if not t.require(handle != null and handle.district == null, "premise: a lone house built"):
		return
	t.expect_eq(handle.vehicles(), [], "a lone house has no vehicle parked")
	t.expect_eq(_lines("parking bays"), ["No parking bays: no vehicles placed (5 asked for)"],
			"and that none could be placed is logged")
	_said.clear()
	MatchVehicles.populate(world, house, 0, 1)
	t.expect_eq(_lines("parking bays"), [], "with none asked for, nothing is logged")
	await _free(t, { "viewport": viewport })


## How far (px) from `point` the raw `map`'s nearest floor is.
func _gap(map: RID, point: Vector2) -> float:
	return NavPlan.closest(map, point).distance_to(point)


## Whether the raw `map` has no floor at or near any of `spots`.
func _carved(map: RID, spots: Array) -> bool:
	return spots.all(func(p: Vector2) -> bool: return _gap(map, p) > CARVED_BY)


func _spots(vehicles: Array) -> Array:
	return vehicles.map(func(v: Node2D) -> Vector2: return v.global_position)


## The first bake carves them from the planning, steering and ring maps, nothing re-bakes for having
## them, and they go with the world.
func _check_first_bake(t: TestContext) -> void:
	var built := await _build(t, { "seed": SEEDS[1], "vehicles": ALL })
	var handle: MatchHandle = built["handle"]
	var told := _count_rebakes(handle)
	var listed: Dictionary = handle.nav.stopped_vehicles()
	var spots := _spots(handle.vehicles())
	var near := _check_carved(t, handle, spots)
	t.expect_eq(listed["outlines"].size(), spots.size(), "all count as stopped at once")
	await t.seconds(3.0)
	t.expect_eq(handle.nav.stopped_vehicles()["version"], listed["version"],
			"and none joins, leaves or moves afterwards")
	var vehicles := handle.vehicles()
	t.check(_spots(vehicles) == spots, "none has moved")
	# The match's world alone is freed, as at a match's end: one parked beside it would stay.
	vehicles = t.world.get_tree().get_nodes_in_group(&"vehicles")
	handle.world.queue_free()
	await t.frames(3)
	t.expect_eq(vehicles.filter(is_instance_valid).size(), 0, "they are gone with the world")
	await _free(t, built)
	# Control: without them those very points are floor.
	var bare := await _build(t, { "seed": SEEDS[1] })
	var bare_told := _count_rebakes(bare["handle"])
	_check_floor(t, NavWorld.map_of((bare["handle"] as MatchHandle).world), spots, near)
	await t.seconds(3.0)
	t.expect_eq(told[0], bare_told[0], "no re-bake is started just by having them")
	await _free(t, bare)


## Control: `spots` (the planning map) and `near` (the ring) are floor on `map`'s world.
func _check_floor(t: TestContext, map: RID, spots: Array, near: Array) -> void:
	var ring := NavRing.map_of(map)
	t.expect_eq(spots.filter(func(p: Vector2) -> bool: return _gap(map, p) > ON_FLOOR), [],
			"premise: with none parked those bays are floor")
	t.expect_eq(near.filter(func(p: Vector2) -> bool: return _gap(ring, p) > ON_FLOOR), [],
			"premise: and so are the ring's points")


## A count, `[n]`, of the re-bakes of `handle`'s nav from now on.
func _count_rebakes(handle: MatchHandle) -> Array:
	var told := [0]
	handle.nav.updater.rebaked.connect(func() -> void: told[0] += 1)
	return told


## Asked at once, before any tick of the re-baker: only the first bake has run. Returns the points
## of the vehicles that lie in the planning ring (their bays reach only its edge).
func _check_carved(t: TestContext, handle: MatchHandle, spots: Array) -> Array:
	var planning := NavWorld.map_of(handle.world)
	t.check(_carved(planning, spots), "the first bake carves every vehicle from the planning map")
	t.check(_carved(NavBuilder.steering_map(planning), spots), "and from the steering tiles")
	var near := _in_ring(handle)
	var ring := NavRing.map_of(planning)
	if not t.require(ring.is_valid() and not near.is_empty(), "premise: some reach into the ring"):
		return []
	t.expect_eq(near.filter(func(p: Vector2) -> bool: return _gap(ring, p) <= ON_FLOOR), [],
			"and from the planning ring (%d points)" % near.size())
	return near


## The points of the vehicles' footprints, a little inside their edges, that the ring covers.
func _in_ring(handle: MatchHandle) -> Array:
	var covered := NavRing.covered(
		NavRing.rect_of(handle.rooms, WorldGen.district_bounds(handle.district)),
	)
	var out: Array = []
	for v: Node2D in handle.vehicles():
		var box := Bays.box(v).grow(-8.0)
		for x in 9:
			for y in 9:
				var p := box.position + box.size * Vector2(x, y) / 8.0
				if covered.has_point(p) and Geometry2D.is_point_in_polygon(p, Bays.hull(v)):
					out.append(p)
	return out


## What a match of `handle` drew for each character: gun and looks.
func _drawn(characters: Array) -> Array:
	return characters.map(
		func(c: Node) -> Array:
			return [
				String(c.name), c.inventory.item_name(), c.wardrobe.style, c.wardrobe.look_seed,
			],
	)


## The same seed with and without vehicles: the same guns, looks and, clear of them, spots.
func _check_unshifted(t: TestContext) -> void:
	for seed_value: int in SEEDS:
		var overrides := {
			"seed": seed_value, "civilians": 60, "wait_nav": false,
			"defenders": { "count": 3 }, "invaders": { "count": 4 },
		}
		var bare := await _build(t, overrides)
		var was := _snapshot(bare["handle"])
		await _free(t, bare)
		var full := await _build(t, overrides.merged({ "vehicles": ALL }, true))
		var after: MatchHandle = full["handle"]
		var now := _snapshot(after)
		var at := "seed %d with vehicles" % seed_value
		t.check(now["guns"] == was["guns"], "%s: the same guns and styles" % at)
		t.check(now["looks"] == was["looks"], "%s: the same civilians and looks" % at)
		t.expect_eq(_moved(after, was["spots"], now["spots"]), [],
				"%s: nobody clear of them starts elsewhere" % at)
		await _free(t, full)


func _snapshot(handle: MatchHandle) -> Dictionary:
	return {
		"guns": _drawn(handle.combatants),
		"looks": _drawn(handle.crowd.civilians),
		"spots": _spots(handle.combatants + handle.crowd.civilians),
	}


## Those of `was` that stood clear of every vehicle and now stand elsewhere (`now`).
func _moved(handle: MatchHandle, was: Array, now: Array) -> Array:
	var out: Array = []
	for i in mini(was.size(), now.size()):
		if (now[i] as Vector2).distance_to(was[i]) > 1.0 and _far_from_vehicles(handle, was[i]):
			out.append([i, was[i], now[i]])
	return out


func _far_from_vehicles(handle: MatchHandle, point: Vector2) -> bool:
	return handle.vehicles().all(
		func(v: Node2D) -> bool: return not Bays.box(v).grow(WELL_CLEAR).has_point(point),
	)


## Main: its run's export feeds the spec, and the vehicles' textures are drawn as it builds.
func _check_main(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	Engine.set_meta("skip_setup", true)
	var main: Node2D = MainProbe.open(viewport, { "house_seed": SEEDS[0], "parked_vehicles": 6 })
	Engine.remove_meta("skip_setup")
	var parked := func() -> Array:
		var world := main.get_node_or_null("World")
		return [] if world == null else world.get_children().filter(
			func(n: Node) -> bool: return n.is_in_group(&"vehicles"),
		)
	t.check(await t.until(func(): return parked.call().size() == 6, 30.0),
			"Main's run.parked_vehicles parks that many")
	await MainProbe.close(t, viewport)

	var second := MainProbe.viewport(t)
	var other: Node2D = MainProbe.open(second)
	VehicleSkin.clear()
	var handle: MatchHandle = await other.start_match(MatchBuilder.spec({
		"seed": SEEDS[0], "vehicles": ALL, "civilians": 0,
		"defenders": { "count": 1 }, "invaders": { "count": 0 },
	}))
	if not t.require(handle != null, "Main builds the match"):
		return
	var drawn := VehicleSkin.count()
	t.check(drawn > 0, "their textures are drawn by the time the match is built (%d)" % drawn)
	# Building each mesh again asks for every texture it wears: none of them may be new.
	for v: Node2D in handle.vehicles():
		VehicleMesh.build(v).free()
	t.expect_eq(VehicleSkin.count(), drawn, "every parked vehicle's textures are among them")
	await t.seconds(2.0)
	t.expect_eq(VehicleSkin.count(), drawn, "and none is drawn once it plays")
	await MainProbe.close(t, second)
