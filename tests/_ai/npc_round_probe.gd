extends RefCounted
## One NPC's way past the vehicle in its lane, as sampled each frame until it is past (not a test):
## `const Walk := preload("res://tests/_ai/npc_round_probe.gd")`.

const Bays := preload("res://tests/_vehicle/bay_probe.gd")
## How near (px) an NPC's middle may come to a vehicle's outline. Its body circle is 14 px in
## radius, so one that walks into a vehicle stands at 14; the 2 px over that is the margin.
const CLEAR_OF := 16.0
## How far (px) a vehicle may have been nudged and still count as left alone.
const SHOVED := 3.0

var npc: Node2D
var vehicle: Node2D
var brain: Node
var who := ""
var from := Vector2.ZERO
var closest := INF
var stalled := 0.0
## How far along (px) the NPC is once it is past the vehicle.
var past_x := 0.0


func _init(t: TestContext, npc_id: StringName, vehicle_id: StringName, past_at: float) -> void:
	npc = t.actor(npc_id)
	vehicle = t.vehicle(vehicle_id) as Node2D
	brain = t.controller(npc_id, &"current_act")
	who = "the %s, round the %s" % [npc_id, vehicle_id]
	from = vehicle.global_position
	past_x = past_at


func past() -> bool:
	return npc.global_position.x >= past_x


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
