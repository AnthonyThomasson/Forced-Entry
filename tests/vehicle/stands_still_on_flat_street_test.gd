extends GameTest
## V10 (#360): on flat street a car or van stands still on its springs: it does not bob, its hull is
## clear of the floor, and, its engine off, it sleeps. A driver sitting in one with the engine
## running finds it just as still; and woken, a parked one does not bob either. On road slabs
## (across a seam) and on the pavement, far from the origin. Once settled a vehicle lies exactly
## still, its 3D body's pose unchanged from frame to frame, so a lot of them costs nothing to
## follow.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const AT := Vector2(6000, 6000)
## Each vehicle: kind, floor, where on the street.
const PARKED := [
	[&"car", Street.ROAD, Vector2(600, 100)],
	[&"van", Street.ROAD, Vector2(1000, 100)],
	[&"car", Street.PAVEMENT, Vector2(600, 600)],
	[&"van", Street.PAVEMENT, Vector2(1000, 600)],
]
const DRIVEN := Vector2(1500, 100)
## How long to settle before looking, and how long to look (s).
const SETTLE := 3.0
const LOOK := 2.0
## The most a still vehicle may move (px) and lean (rad) while looked at.
const BOB := 0.05
const LEAN := deg_to_rad(0.1)


func describe() -> Dictionary:
	return {
		"name": "A vehicle stands still on flat street",
		"description": "Parked cars and vans on road slabs and pavement, and one with its engine "
			+ "idling: none bobs or leans, the hulls are clear of the floor, the parked ones "
			+ "sleep.",
		"tags": ["vehicle", "car", "van", "3d", "suspension", "sleep", "street"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2400, 1200), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	for i in PARKED.size():
		s.vehicle(_id(i), PARKED[i][0], Vector2(250 + 500 * i, 800))
	s.vehicle(&"driven", &"car", Vector2(250, 300))
	s.actor(&"me", &"puppet", Vector2(2000, 1000))


func run(t: TestContext) -> void:
	var ids: Array = range(PARKED.size()).map(_id) + [&"driven"]
	for id in ids:
		if not Probe.ready(t, id, [&"me"] if id == &"driven" else []):
			return
	_lay_street(t)
	await t.frames(3)
	for i in PARKED.size():
		await VehicleRide.move_vehicle(t, t.vehicle(_id(i)) as Node2D, AT + PARKED[i][2], 0.0)
	var driven := t.vehicle(&"driven") as Node2D
	await VehicleRide.move_vehicle(t, driven, AT + DRIVEN, 0.0)
	await t.seconds(0.5)
	if not t.require(
		await VehicleRide.board_by(t, &"me", driven, &"front_left"), "the driver gets in"
	):
		return
	await t.seconds(SETTLE)
	for i in PARKED.size():
		t.check(Street.asleep(t.vehicle(_id(i))), "%s is asleep, parked" % _what(i))
	t.check(not Street.asleep(driven), "premise: the driven car is awake, its engine running")
	await _stand(t, ids, "standing")
	for i in PARKED.size():
		t.vehicle(_id(i)).set("sleeping", false)
	await _stand(t, ids, "woken")
	await t.seconds(SETTLE)
	for i in PARKED.size():
		t.check(Street.asleep(t.vehicle(_id(i))), "%s sleeps again" % _what(i))


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _what(i: int) -> String:
	return "the %s on the %s" % [
		PARKED[i][0], "road" if PARKED[i][1] == Street.ROAD else "pavement",
	]


func _lay_street(t: TestContext) -> void:
	# road across a seam, pavement below it
	Street.lay(t, Rect2(AT, Vector2(800, 250)), "asphalt", "RoadA")
	Street.lay(t, Rect2(AT + Vector2(800, 0), Vector2(1200, 250)), "asphalt", "RoadB")
	Street.lay(t, Rect2(AT + Vector2(0, 450), Vector2(2000, 300)), "sidewalk", "Pavement")


## Look at every vehicle for a while: none moves or leans, each rides level with its floor and
## clear of it.
func _stand(t: TestContext, ids: Array, how: String) -> void:
	var seen := {}
	for id in ids:
		var pose := TwinSpace.leader_of(t.vehicle(id)).global_transform
		seen[id] = {
			"low": INF, "high": -INF, "lean": 0.0, "clear": true, "pose": pose, "shifted": 0,
		}
	for _frame in int(LOOK * 60):
		await t.frames(1)
		for id in ids:
			var v := t.vehicle(id)
			var height := Street.height(v)
			var pose := TwinSpace.leader_of(v).global_transform
			seen[id]["shifted"] += int(pose != seen[id]["pose"])
			seen[id]["pose"] = pose
			seen[id]["low"] = minf(seen[id]["low"], height)
			seen[id]["high"] = maxf(seen[id]["high"], height)
			seen[id]["lean"] = maxf(seen[id]["lean"], Street.tilt(v))
			seen[id]["clear"] = seen[id]["clear"] and Street.clear_of_floors(t, v, 4.5)
	for i in ids.size():
		var id: StringName = ids[i]
		var look: Dictionary = seen[id]
		var what := "%s (%s)" % ["the driven car" if id == &"driven" else _what(i), how]
		var floor_height: float = Street.ROAD if id == &"driven" else PARKED[i][1]
		t.check(look["high"] - look["low"] <= BOB, "%s does not bob (%.3f px)"
			% [what, look["high"] - look["low"]])
		t.check(look["shifted"] == 0, "%s lies exactly still (its pose changed in %d frames)"
			% [what, look["shifted"]])
		t.check(look["lean"] <= LEAN, "%s stands level (%.3f deg)"
			% [what, rad_to_deg(look["lean"])])
		t.expect_near(look["high"], floor_height, 0.1, "%s rides level with its floor" % what)
		t.check(look["clear"], "%s holds its hull 4.5 px clear of the floor" % what)
