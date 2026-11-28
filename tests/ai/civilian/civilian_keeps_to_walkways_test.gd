extends GameTest
## #270, docs/civilians.md: a district's civilians walk its walkways. Over a long walk each keeps
## its centre on a sidewalk or a crossing, leaves a block only by a crossing, enters no tower (the
## house among them), holds one pace of its own well under a walk and never runs, and some stop for
## a while at a corner.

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


func describe() -> Dictionary:
	return {
		"name": "Civilians walk the sidewalks and crossings at their own pace",
		"description": "12 civilians walk a district for 45 s: on sidewalks and crossings only, "
			+ "never in a tower, each at its own pace under a walk, never running, some pausing.",
		"tags": ["ai", "civilian", "district", "walkway", "match"],
		"timeout": 150.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.declared_match({
		"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": COUNT,
	})


func run(t: TestContext) -> void:
	var civilians: Array = t.world.match_handle["civilians"]
	if not t.require(civilians.size() == COUNT, "%d civilians stand" % civilians.size()):
		return
	var seen := {}
	for civilian: Node2D in civilians:
		seen[civilian] = {
			"at": civilian.global_position, "walked": 0.0, "paces": {}, "still": 0.0,
			"paused": false, "off": Vector2.INF, "tower": -1, "ran": false,
		}
	await _watch(t, civilians, seen)
	_judge(t, civilians, seen)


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
		_check_pace(t, civilian.name, s["paces"].keys(), paces)
		paused += int(s["paused"])
		far += int(s["walked"] > 1500.0)
	t.check(paces.size() >= COUNT - 2, "their paces differ (%s)" % str(paces.keys()))
	t.check(paused > 0, "some stopped at a corner (%d)" % paused)
	t.check(far > 0, "some walked a long way (%d)" % far)


## One pace of its own, between 0.4 and 0.7 of a walk.
func _check_pace(t: TestContext, who: String, own: Array, paces: Dictionary) -> void:
	if not t.check(own.size() == 1, "%s holds one pace (%s)" % [who, own]):
		return
	t.check(own[0] > 0.399 and own[0] < 0.701, "%s walks at %s" % [who, own[0]])
	paces[own[0]] = true
