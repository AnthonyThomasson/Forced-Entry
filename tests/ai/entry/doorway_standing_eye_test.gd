extends GameTest
## A way in's corners and a room's defend spot are the house's own (#319): judged from a standing
## eye, whoever asks and whatever its posture or its own sight switch. A ducked defender and one
## with its sight off ask first, so what they ask for is what they lay, and get what a standing
## sighted one gets: the corners `doorway_geometry_capture.json` holds (taken from a standing eye,
## `ai/entry/doorway_geometry_capture`) for every way into every room, and the defend spot the
## standing defender is ordered to in every room (`docs/leadership.md` LD8), read off the ORDER
## option of its snapshot.

const DoorwayCapture := preload("res://tests/_ai/doorway_capture_probe.gd")
const Codec := preload("res://scenes/ai/perception/squad_order_codec.gd")
const CAPTURE := "res://tests/ai/entry/doorway_geometry_capture.json"
const PLAN := "garage_home"
const SEED := 1
## The defenders, in the order they ask: the one ducked and the one with its sight off first.
const ASKERS := [&"ducked", &"blind", &"stander"]
## How near (px) a corner or a spot must be to the standing eye's.
const TOLERANCE := 0.01


func describe() -> Dictionary:
	return {
		"name": "Corners and defend spots are judged from a standing eye",
		"description": "A ducked defender and a sight-off one get the corners and the defend "
			+ "spots a standing sighted one gets (#319).",
		"tags": ["ai", "entry", "geometry", "leadership", "scripted"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.switch(&"worldgen.doors", false)
	s.house(SEED, PLAN)
	s.von_down()
	# Out past the front door, clear of the house.
	for i in ASKERS.size():
		s.actor(ASKERS[i], &"defender", Vector2(-200.0 + 200.0 * i, 300.0))
	s.set_props(&"blind", "GoalController", { "tuning:senses:vision_enabled": false })


func run(t: TestContext) -> void:
	# The NPCs' first looks hand their perception the house.
	await t.frames(8)
	var captured: Dictionary = DoorwayCapture.read(CAPTURE).get("%s#%d" % [PLAN, SEED], {})
	if not t.require(not captured.is_empty(), "premise: the house is captured"):
		return
	var ducked := t.actor(&"ducked")
	if not t.require(
			ducked.posture.set_stance(&"crouch")
				and SightRay.posture_of(ducked) == BodyHeights.DUCK,
			"premise: the ducked defender is ducked",
	):
		return
	# No frame passes from here: the behaviour has no chance to stand the ducked one up.
	for id: StringName in ASKERS:
		_check_corners(t, id, captured)
	_check_defend_spots(t)


## The corners `id` gets for every way in are the captured ones.
func _check_corners(t: TestContext, id: StringName, captured: Dictionary) -> void:
	var wrong: Array = []
	for key: String in captured:
		var way := key.split(">")
		var got: RefCounted = _perception(t, id).entry.geometry(way[0], way[1])
		if got == null or not _same(DoorwayCapture.plain(got.corners()), captured[key]["corners"]):
			wrong.append(key)
	t.check(
		wrong.is_empty(),
		"%s gets a standing eye's corners (%d of %d ways in differ: %s)"
			% [id, wrong.size(), captured.size(), wrong],
	)


## Whether the plain corners `got` are the captured `want`.
func _same(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i in got.size():
		var a: Dictionary = got[i]
		var b: Dictionary = want[i]
		if (bool(a["hard"]) != bool(b["hard"])
				or bool(a["near"]) != bool(b["near"])
				or int(a["side"]) != int(b["side"])
				or Vector2(a["pos"][0], a["pos"][1]).distance_to(
					Vector2(b["pos"][0], b["pos"][1])) > TOLERANCE):
			return false
	return true


## Each asker's defend spot in every room is the standing defender's.
func _check_defend_spots(t: TestContext) -> void:
	var wrong: Array = []
	var asked := 0
	for room: Dictionary in t.rooms:
		var key := String(room["key"])
		var want := _defend_spot(t, &"stander", key)
		if want == Vector2.INF:
			continue
		asked += 1
		for id: StringName in [&"ducked", &"blind"]:
			var got := _defend_spot(t, id, key)
			if got.distance_to(want) > TOLERANCE:
				wrong.append("%s in %s: %s, standing %s" % [id, key, got, want])
	t.require(asked > 0, "premise: rooms to defend (%d)" % asked)
	t.check(wrong.is_empty(), "every defend spot is the standing one (differ: %s)" % [wrong])


## The spot `id` is offered by an order to defend room `room`, Vector2.INF with none.
func _defend_spot(t: TestContext, id: StringName, room: String) -> Vector2:
	var npc := t.actor(id)
	var perception := _perception(t, id)
	perception.orders.process(Codec.encode({
		"id": hash("%s %s" % [id, room]), "leader": npc, "faction": npc.faction, "to": [npc],
		"kind": "defend_room", "room": room, "frame": GameClock.frame(),
	}))
	var options: Array = perception.sense("Hold the house.", "", 0).group("order")["options"]
	return Vector2.INF if options.is_empty() else options[0]["params"]["spot"]


func _perception(t: TestContext, id: StringName) -> Node:
	return TestContext.controller_of(t.actor(id)).get("_perception")
