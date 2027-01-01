extends GameTest
## Performance guard for an ambush order (`docs/leadership.md` LD15, LD29, Performance): a crew of
## three AI defenders in a generated downtown district (the match guards' district,
## `Perf.MATCH_SEED` on `Perf.MATCH_PLAN`, built as Main builds a match with no invaders) is
## ordered, inside the measured window, to ambush a doorway nobody has ranked the posts of yet: a
## doorway of its leader's room into the next room, from the leader's room, the leader itself among
## the recipients as the defenders' ambush rule orders it. Each recipient's decision snapshot lays
## its post (the doorway's candidate posts ranked: hidden first, then shielded from an entry's
## grenade, `EntryPosts`), one decision a frame (`DecisionBudget`). Every frame of the window holds
## the smooth-match standard (`Perf.within_frames`), the worst one the frame the ranking lands in.
## Scripted Von; nobody fights. Headless measures CPU only.
## Where main-thread instructions are counted the frames are judged on them, and on the ms
## only in a quiet run (`perf-instructions.md`).
## Baseline in the district on a quiet machine (load 3, no other Godot, three runs): avg 1.6 ms, p95
## 1.9 to 2.3, max 22 to 23 (a lone house: avg 1.6, max 20). Passes in every run.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const OrderBrain := preload("res://tests/_ai/order_brain_probe.gd")
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const CREW := 3
## Test seconds before the window: the house's doorways are laid (`Doorways.warm_geometry`) and
## the crew has made its first decisions.
const WARMUP_S := 2.0
## The window, and the frame of it the order is posted on.
const MEASURE_FRAMES := 120
const ORDER_AT := 10
## The primitive an ambusher runs.
const AMBUSH := "ambush"


func describe() -> Dictionary:
	return {
		"name": "An ambush order to a crew stays within the frame budget",
		"description": "Three AI defenders ordered to ambush a doorway not yet ranked; every frame "
			+ "of the window, the ones their posts are laid in too, holds the smooth-match "
			+ "standard (LD15, LD29).",
		"tags": ["ai", "scripted", "leadership", "ambush"],
		"timeout": 40.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	# A planning bake lands `district_frames` game frames after its start and its thread takes 110
	# to 135 ms (banded: `NavBands`; 170 to 190 ms before). This guard's headless frames are about 3
	# ms, so the game's 36 frames are about 110 ms here, no more than the thread, and a landing
	# the thread is late for holds a frame for the rest of its run (max 35 to 38 ms against 33). In
	# play a frame is 16.7 ms and 36 of them are about 600 ms. So the guard counts 50 frames (about
	# 150 ms) for itself; the harness restores the game's count after.
	s.set_static(NavBakeConfig, &"district_frames", 50)
	s.district(Perf.MATCH_SEED, Perf.MATCH_PLAN)
	s.von_script([])
	s.switch(&"audio.sound", false)
	s.declared_match({ "defenders": { "count": CREW }, "invaders": { "count": 0 } })


func run(t: TestContext) -> void:
	var crew: Array = t.world.match_handle.combatants
	var squad: Node = t.world.squad(Factions.HOUSEHOLD)
	if not t.require(
			crew.size() == CREW and squad != null and squad.leader() != null,
			"premise: a crew of %d with its squad and an AI leader (%d)" % [CREW, crew.size()],
	):
		return
	await t.seconds(WARMUP_S)
	var rooms: Array = t.world.match_handle.rooms
	var room := HouseRooms.key_at(squad.leader().global_position, rooms)
	var opening := _interior_doorway(t.world.match_handle.doorways.openings(), room)
	if not t.require(
			opening != "",
			"premise: the leader stands in a room (%s) with a doorway into another" % room,
	):
		return
	var posted_orders: Array = []  # A lambda captures a var by value: filled in place.
	var post := func(i: int) -> void:
		if i == ORDER_AT:
			posted_orders.append(
				squad.issue({ "kind": "ambush", "to": crew, "opening": opening, "room": room }),
			)
	var stats := await Perf.frame_stats(t, MEASURE_FRAMES, post)
	if not t.require(
			not posted_orders.is_empty() and posted_orders[0] != null,
			"premise: the ambush order was posted (%s)" % [posted_orders],
	):
		return
	var posted := crew.filter(
		func(c): return OrderBrain.primitive(TestContext.controller_of(c, &"debug_state")) == AMBUSH
	)
	if not t.require(
			posted.size() == CREW,
			"premise: every member took its ambush within the window (%d of %d)"
				% [posted.size(), CREW],
	):
		return
	Perf.within_frames(t, "ambush order", stats)


## The id of the first doorway (by id) of room `room` that joins it to another room, or "".
func _interior_doorway(openings: Array, room: String) -> String:
	var ids: Array = []
	for o: Dictionary in openings:
		var joins := HouseRooms.joins(o)
		if joins.size() == 2 and joins.has(room):
			ids.append(HouseRooms.opening_id(o))
	ids.sort()
	return "" if ids.is_empty() else String(ids[0])
