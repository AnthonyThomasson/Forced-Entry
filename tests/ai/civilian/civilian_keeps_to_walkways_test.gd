extends GameTest
## #270, docs/civilians.md: a district's civilians walk its walkways. Over a long walk each keeps
## its centre on a sidewalk or a crossing, leaves a block only by a crossing, enters no tower (the
## house among them), goes at one pace of its own well under a walk (as fast over the ground as it
## asks) and never runs, and some stop for a while at a corner. Along a side a tower stands close
## to, it goes at that pace still.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const COUNT := 12
const SECONDS := 45.0
## Frames between two looks.
const EVERY := 6
## A civilian this long (s) at one spot by a walkway node has paused there: longer than the stand
## before its first step.
const PAUSED := 1.4
const STILL := 1.0
const BY_NODE := 16.0
## A side is close by a tower where its podium stands this near (px) the line.
const FLUSH := 16.0
## How many such sides are timed, and how much of each end is left out (px).
const SIDES := 6
const ENDS := 60.0


func describe() -> Dictionary:
	return {
		"name": "Civilians walk the sidewalks and crossings at their own pace",
		"description": "12 civilians walk a district for 45 s: on sidewalks and crossings only, "
			+ "never in a tower, each at its own pace under a walk, never running, some pausing; "
			+ "one walks the sides close by a tower at full pace.",
		"tags": ["ai", "civilian", "district", "walkway", "match"],
		"timeout": 150.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# Only without parking lots do SIDES sides of this district have a tower close by.
	s.switch(&"worldgen.lots", false)
	s.von_down()
	s.declared_match({
		"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": COUNT,
	})


func run(t: TestContext) -> void:
	var civilians: Array = t.world.match_handle.civilians
	if not t.require(civilians.size() == COUNT, "%d civilians stand" % civilians.size()):
		return
	var seen := {}
	for civilian: Node2D in civilians:
		seen[civilian] = {
			"at": civilian.global_position, "walked": 0.0, "paces": {}, "still": 0.0,
			"paused": false, "off": Vector2.INF, "tower": -1, "ran": false, "speeds": [],
		}
	await _watch(t, civilians, seen)
	_judge(t, civilians, seen)
	await _by_a_tower(t, civilians)


## Look at every civilian every few frames for `SECONDS`.
func _watch(t: TestContext, civilians: Array, seen: Dictionary) -> void:
	var district: Node2D = t.world.district
	var ground := {
		"district": district,
		"streets": DistrictReads.get_district_street(district),
		"strips": Walk.crossings(district),
		"nodes": DistrictWalkways.of(district)["nodes"],
	}
	var until := t.time + SECONDS
	while t.time < until:
		await t.frames(EVERY)
		for civilian: Node2D in civilians:
			_look(civilian, seen[civilian], ground)


## Take what `civilian` shows now into `s`.
func _look(civilian: Node2D, s: Dictionary, ground: Dictionary) -> void:
	var at := civilian.global_position
	var moved := at.distance_to(s["at"])
	var step := float(EVERY) / Engine.physics_ticks_per_second
	s["walked"] += moved
	s["at"] = at
	s["still"] = s["still"] + step if moved < STILL else 0.0
	if s["still"] >= PAUSED and _by_node(ground["nodes"], at):
		s["paused"] = true
	if not Walk.on_foot(ground["streets"], ground["strips"], at):
		s["off"] = at.round()
	if Walk.tower_at(ground["district"], at) >= 0:
		s["tower"] = Walk.tower_at(ground["district"], at)
	var push: float = civilian.movement.move_input.length()
	if push > 0.0:
		s["paces"][snappedf(push, 0.001)] = true
	if push > 0.0 and moved > 0.0:
		s["speeds"].append(moved / step)
	s["ran"] = s["ran"] or civilian.movement.run_input or civilian.movement.is_running()


func _by_node(nodes: PackedVector2Array, at: Vector2) -> bool:
	for node in nodes:
		if node.distance_to(at) < BY_NODE:
			return true
	return false


func _judge(t: TestContext, civilians: Array, seen: Dictionary) -> void:
	var paces := {}
	var paused := 0
	var far := 0
	for civilian: Node2D in civilians:
		var s: Dictionary = seen[civilian]
		t.check(s["off"] == Vector2.INF, "%s left the sidewalk at %s" % [civilian.name, s["off"]])
		t.check(s["tower"] < 0, "%s entered tower %d" % [civilian.name, s["tower"]])
		t.check(not s["ran"], "%s ran" % civilian.name)
		t.check(
			s["walked"] > 600.0,
			"%s walked only %.0f px in %.0f s" % [civilian.name, s["walked"], SECONDS],
		)
		_check_pace(t, civilian, s, paces)
		paused += int(s["paused"])
		far += int(s["walked"] > 1500.0)
	t.check(paces.size() >= COUNT - 2, "their paces differ (%s)" % str(paces.keys()))
	t.check(paused > 0, "some stopped at a corner (%d)" % paused)
	t.check(far > 0, "some walked a long way (%d)" % far)


## One pace of its own, between 0.4 and 0.7 of a walk, asked of its legs and made good over the
## ground (its usual speed: others in the way slow it now and then).
func _check_pace(t: TestContext, civilian: Node2D, s: Dictionary, paces: Dictionary) -> void:
	var who := civilian.name
	var own: Array = s["paces"].keys()
	if not t.check(own.size() == 1, "%s holds one pace (%s)" % [who, own]):
		return
	t.check(own[0] > 0.399 and own[0] < 0.701, "%s walks at %s" % [who, own[0]])
	paces[own[0]] = true
	var speeds: Array = s["speeds"]
	speeds.sort()
	var usual: float = speeds[int(speeds.size() * 0.7)] / civilian.movement.walk_speed()
	t.check(
		absf(usual - float(own[0])) < 0.08,
		"%s goes %.2f of a walk, asking %.2f" % [who, usual, own[0]],
	)


## The first civilian walks sides a tower's podium stands close by: at its own pace over the
## ground.
func _by_a_tower(t: TestContext, civilians: Array) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var sides := _tower_sides(t.world.district, graph)
	if not t.require(sides.size() == SIDES, "premise: %d sides by a tower" % sides.size()):
		return
	# The others out of the way: nothing else slows it.
	for other: Node2D in civilians.slice(1):
		other.global_position += Vector2(30_000, 0)
	for side: Vector2i in sides:
		await _time_side(t, civilians[0], graph["nodes"], side)


## `civ` walks `side` of the graph's `nodes`: timed away from its ends.
func _time_side(t: TestContext, civ: Node2D, nodes: PackedVector2Array, side: Vector2i) -> void:
	var start := nodes[side.x]
	var along := start.direction_to(nodes[side.y])
	var length := start.distance_to(nodes[side.y])
	civ.global_position = start
	TestContext.controller_of(civ, &"head_for").head_for(side.x, side.y)
	var gone := func() -> float: return (civ.global_position - start).dot(along)
	await t.until(func() -> bool: return gone.call() > ENDS, 6.0)
	var from: float = gone.call()
	var since := t.time
	await t.until(func() -> bool: return gone.call() > length - ENDS, 25.0)
	var pace: float = civ.movement.move_input.length()
	var made: float = (gone.call() - from) / (t.time - since) / civ.movement.walk_speed()
	t.check(made > pace * 0.85, "by the tower, side %s: %.2f, asking %.2f" % [side, made, pace])


## Sidewalk sides with a podium within `FLUSH` px of the line, and no bench, vending machine or
## bin on it (one of those by a lamp can shut the side).
func _tower_sides(district: Node2D, graph: Dictionary) -> Array:
	var nodes: PackedVector2Array = graph["nodes"]
	var podiums := _long_footprints(district)
	var clutter := _solid_clutter(district)
	var out: Array = []
	for edge in Walk.sidewalk_edges(graph):
		var from := nodes[edge.x].move_toward(nodes[edge.y], ENDS)
		var to := nodes[edge.y].move_toward(nodes[edge.x], ENDS)
		var near := func(at: Vector2) -> float:
			return at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))
		var flush := podiums.any(
			func(at: Vector2) -> bool: return near.call(at) < FLUSH + 16.0,
		)
		var cluttered := clutter.any(func(at: Vector2) -> bool: return near.call(at) < 40.0)
		if flush and not cluttered and out.size() < SIDES:
			out.append(edge)
	return out


## The middle of each long solid footprint of the district (its podiums).
func _long_footprints(district: Node2D) -> Array:
	var out: Array = []
	for hole: PackedVector2Array in NavBuilder.furniture_holes(district):
		var box := Rect2(hole[0], Vector2.ZERO)
		for point in hole:
			box = box.expand(point)
		if maxf(box.size.x, box.size.y) > 80.0:
			out.append(box.get_center())
	return out


## Where each bench, vending machine and bin stands.
func _solid_clutter(district: Node2D) -> Array:
	var solid := WorldGen.get_clutter(district).filter(
		func(piece: Dictionary) -> bool:
			return piece["key"] in ["street_bench", "vending_machine", "street_bin"],
	)
	return solid.map(
		func(piece: Dictionary) -> Vector2: return (piece["node"] as Node2D).global_position,
	)
