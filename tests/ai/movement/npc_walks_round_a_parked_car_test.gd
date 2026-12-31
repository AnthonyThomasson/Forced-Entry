extends GameTest
## Issue #346 rule 6: NPCs walk round a parked vehicle. A defender advancing on a far hostile has
## a car parked across its lane, and an invader in the next room a van: each goes round, without
## stalling against it or shoving it.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
## How far along (px) an NPC is once it is past the vehicle in its lane.
const PAST_X := 950.0
const CAR_AT := Vector2(700, 250)
const VAN_AT := Vector2(700, 750)
## How near (px) an NPC's middle may come to a vehicle's outline. Its body circle is 14 px in
## radius, so one that walks into a vehicle stands at 14; the 2 px over that is the margin.
const CLEAR_OF := 16.0
## How far (px) a vehicle may have been nudged and still count as left alone.
const SHOVED := 3.0


func describe() -> Dictionary:
	return {
		"name": "NPCs walk round a parked car",
		"description": "A defender and an invader advance on far hostiles with a car and a van "
			+ "parked across their lanes. Both go round without a stall or a shove.",
		"tags": ["ai", "navigation", "vehicle", "scripted"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	# Two halls with no way between, so each pair sees only itself.
	s.layout([
		{ "key": "north", "type": "living_room", "rect": Rect2(0, 0, 1600, 500) },
		{ "key": "south", "type": "kitchen", "rect": Rect2(0, 500, 1600, 500) },
	])
	s.von_script([{ "pick": "combat" }, { "pick": "advance" }])
	s.switch(&"nav.rebake", true)
	s.switch(&"ai.callouts", false)
	s.vehicle(&"car", &"car", CAR_AT, PI / 2.0)
	s.vehicle(&"van", &"van", VAN_AT, PI / 2.0)
	s.actor(&"defender", &"defender", Vector2(150, CAR_AT.y))
	s.actor(&"invader", &"invader", Vector2(150, VAN_AT.y))
	s.actor(
		&"burglar",
		&"puppet",
		Vector2(1500, CAR_AT.y),
		{ "faction": &"invader", "health:maximum": 1.0e6 },
	)
	s.actor(
		&"resident",
		&"puppet",
		Vector2(1500, VAN_AT.y),
		{ "faction": &"household", "health:maximum": 1.0e6 },
	)


func run(t: TestContext) -> void:
	var walks := [
		Walk.new(t, &"defender", &"car"),
		Walk.new(t, &"invader", &"van"),
	]
	var start := t.time
	while t.time - start < 30.0 and walks.any(func(w: Walk) -> bool: return not w.past()):
		await t.frames(1)
		for walk: Walk in walks:
			walk.sample()
	for walk: Walk in walks:
		walk.check(t)


## One NPC's way past the vehicle in its lane, as sampled each frame until it is past.
class Walk:
	extends RefCounted


	var npc: Node2D
	var vehicle: Node2D
	var brain: Node
	var who := ""
	var from := Vector2.ZERO
	var closest := INF
	var stalled := 0.0


	func _init(t: TestContext, npc_id: StringName, vehicle_id: StringName) -> void:
		npc = t.actor(npc_id)
		vehicle = t.vehicle(vehicle_id) as Node2D
		brain = t.controller(npc_id, &"current_act")
		who = "the %s, round the %s" % [npc_id, vehicle_id]
		from = vehicle.global_position


	func past() -> bool:
		return npc.global_position.x >= PAST_X


	func sample() -> void:
		if past():
			return
		var hull := Bays.hull(vehicle)
		for i in hull.size():
			var near := Geometry2D.get_closest_point_to_segment(
				npc.global_position, hull[i], hull[(i + 1) % hull.size()])
			closest = minf(closest, near.distance_to(npc.global_position))
		stalled = maxf(stalled, float(brain.debug_progress().get("stalled_for", 0.0)))


	func check(t: TestContext) -> void:
		t.check(
			past(),
			"%s: it gets past (x=%.0f, %s)" % [who, npc.global_position.x, brain.current_act()],
		)
		t.check(closest >= CLEAR_OF, "%s: without walking into it (%.1f px)" % [who, closest])
		t.check(stalled < 1.0, "%s: without a stall (%.2f s)" % [who, stalled])
		var shoved := vehicle.global_position.distance_to(from)
		t.check(shoved < SHOVED, "%s: without shoving it (%.1f px)" % [who, shoved])
