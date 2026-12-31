extends GameTest
## Security checkpoints (#344), the ways through a built one, hardware and all: a civilian on foot
## walks from `gate_out` to `gate_in` and back through the open gate, and a civilian's vehicle
## drives each driving lane, in and out, with only that lane's arm up, without being turned or
## stopped, and past 200 px of road touching no post. A car fits every lane, today's 100 px one on a
## plain road too; a van
## (125 wide) fits a parked road's (300 across) and any lane at 340, every road's driving width
## to come (#343), tried at all eight places.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 1
const PARKED := Vector2(-600, -600)
## How far (px) past the arms' line a vehicle must get, how far off its lane's line it may stray and
## how far (rad) its heading may turn.
const PAST := 150.0
const STRAY := 3.0
const TURNED := 0.03
## The vehicles' bodies, by hand: length by width, px.
const SIZES := { &"car": Vector2(220, 110), &"van": Vector2(260, 125) }
## Who drives which.
const DRIVERS := { &"car": &"driver", &"van": &"van_driver" }
## Half a plain road's driving width, px.
const PLAIN_HALF := 100.0
## A road's driving width to come, px.
const WIDE := 340.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walks and drives through a built checkpoint",
		"description": "Through the open gate on foot, both ways, and along each driving lane "
			+ "through its one open arm by car and, where the lane takes it, by van, with all the "
			+ "hardware standing.",
		"tags": ["worldgen", "district", "checkpoint", "gate", "arm", "drive", "van"],
		"timeout": 700.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", PARKED + Vector2(0, -300), civilian)
	s.actor(&"driver", &"puppet", PARKED + Vector2(300, 0), civilian)
	s.actor(&"van_driver", &"puppet", PARKED + Vector2(300, -500), civilian)
	s.vehicle(&"car", &"car", PARKED)
	s.vehicle(&"van", &"van", PARKED + Vector2(0, -500))


func run(t: TestContext) -> void:
	for id: StringName in DRIVERS:
		var vehicle := t.vehicle(id) as Node2D
		if not t.require(
				await VehicleRide.board_by(t, DRIVERS[id], vehicle, &"front_left"),
				"the %s's civilian gets in" % id,
		):
			return
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := await _district(t)
		var built := _built(district)
		t.require(built.size() == 3, "side %d: %d checkpoints" % [side, built.size()])
		for checkpoint: Checkpoint in built:
			var at := "side %d, place %d" % [side, checkpoint.record["place"]]
			await _walk_through(t, checkpoint, at)
			await _drive_through(t, checkpoint, &"car", at)
		await _gone(t, district)
	StaticLedger.override(WorldGenCheckpointConfig, &"side", 1)
	StaticLedger.override(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	await _todays_roads(t)
	var wide: Array[float] = [WIDE, WIDE, WIDE, WIDE]
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", wide)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", wide)
	StaticLedger.override(WorldGenCurbConfig, &"driving_width", WIDE)
	await _wide_roads(t)


## All eight places on the roads as they are: a car through plain (200) and parked (300) roads, a
## van through the parked ones.
func _todays_roads(t: TestContext) -> void:
	var district := await _district(t)
	var halves := {}
	for checkpoint: Checkpoint in _built(district):
		var half: float = checkpoint.record["half"]
		var at := "today's roads, place %d (half %d)" % [checkpoint.record["place"], half]
		halves[half] = true
		await _drive_through(t, checkpoint, &"car", at)
		if half > 100.0:
			await _drive_through(t, checkpoint, &"van", at)
	t.check(halves.has(100.0) and halves.has(150.0), "plain and parked roads: %s" % [halves.keys()])
	await _gone(t, district)


## All eight places with every road's driving width `WIDE`: a car and a van.
func _wide_roads(t: TestContext) -> void:
	var district := await _district(t)
	var built := _built(district)
	t.require(built.size() == Checkpoints.PLACES, "%d wide checkpoints" % built.size())
	for checkpoint: Checkpoint in built:
		var at := "340 roads, place %d" % checkpoint.record["place"]
		t.expect_near(checkpoint.record["half"], WIDE * 0.5, 0.1, "%s: half the width" % at)
		for id: StringName in DRIVERS:
			await _drive_through(t, checkpoint, id, at)
	await _gone(t, district)


func _district(t: TestContext) -> Node:
	var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
	await t.frames(3)
	return district


func _gone(t: TestContext, district: Node) -> void:
	district.queue_free()
	await t.frames(2)


func _built(district: Node) -> Array:
	return district.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is Checkpoint,
	)


## Through the open gate from the city side to the far side and back.
func _walk_through(t: TestContext, checkpoint: Checkpoint, at: String) -> void:
	var walker := t.actor(&"walker") as Node2D
	var puppet := t.puppet(&"walker")
	var people: Dictionary = checkpoint.record["points"]["people"]
	walker.global_position = people["gate_out"]
	await t.frames(3)
	t.check(checkpoint.gate.request_open(walker), "%s: the gate opens" % at)
	await t.seconds(1.2)
	for leg: String in ["gate_in", "gate_out"]:
		puppet.walk_to(people[leg])
		var there := await t.until(
			func(): return walker.global_position.distance_to(people[leg]) < 8.0, 4.0,
		)
		t.check(there, "%s: the walker reaches %s (at %v)" % [at, leg, _own(checkpoint, walker)])
	puppet.stop()
	walker.global_position = PARKED + Vector2(0, -300)


## Along each lane through its open arm, by vehicle `id`: the one coming in, then the one going
## out, the other arm shut all the while.
func _drive_through(t: TestContext, checkpoint: Checkpoint, id: StringName, at: String) -> void:
	var record := checkpoint.record
	var outward: Vector2 = record["outward"]
	var arm_y: float = record["arm_y"]
	for way: Array in [
		["in", "wait_in", checkpoint.arm_in, -outward, arm_y + PAST, checkpoint.arm_out],
		["out", "wait_out", checkpoint.arm_out, outward, arm_y - PAST, checkpoint.arm_in],
	]:
		await _drive_lane(t, checkpoint, way, id, "%s, the %s going %s" % [at, id, way[0]])


## One lane, `way` `[name, its wait point, its arm, the heading, the own y to reach, the other
## arm]`.
func _drive_lane(
	t: TestContext,
	checkpoint: Checkpoint,
	way: Array,
	id: StringName,
	at: String,
) -> void:
	var vehicle := t.vehicle(id) as Node2D
	var arm: CheckpointPart = way[2]
	var from: Vector2 = checkpoint.record["points"]["cars"][way[1]]
	var heading: float = (way[3] as Vector2).angle()
	var home := vehicle.global_position
	await VehicleRide.move_vehicle(t, vehicle, from, heading)
	t.check(arm.request_open(vehicle), "%s: the arm opens" % at)
	await t.seconds(1.2)
	t.expect_eq((way[5] as CheckpointPart).open_amount(), 0.0, "%s: only its own arm up" % at)
	await _cross(t, checkpoint, way, id, at)
	vehicle.linear_velocity = Vector2.ZERO
	await VehicleRide.move_vehicle(t, vehicle, home, 0.0)
	arm.request_close()
	t.check(await t.until(func(): return arm.open_amount() == 0.0, 3.0), "%s: it shuts" % at)


## Drive across, watching the posts, the lane's line and the heading.
func _cross(
	t: TestContext,
	checkpoint: Checkpoint,
	way: Array,
	id: StringName,
	at: String,
) -> void:
	var vehicle := t.vehicle(id) as Node2D
	var puppet := t.puppet(DRIVERS[id])
	var lane := _own(checkpoint, vehicle).x
	var heading := vehicle.global_rotation
	var goal: float = way[4]
	var past := 1.0 if way[0] == "in" else -1.0
	var seen := { "stray": 0.0, "turn": 0.0, "touched": [] }
	puppet.drive(0.6, 0.0, false)
	var through := await t.until(
		func():
			_watch(checkpoint, vehicle, SIZES[id], seen, Vector2(lane, heading))
			return (_own(checkpoint, vehicle).y - goal) * past > 0.0,
		6.0,
	)
	puppet.drive(0.0, 0.0, false)
	t.check(through, "%s: it gets through (at %v)" % [at, _own(checkpoint, vehicle)])
	# a plain road's 100 px lane leaves a car 1 px at the post, less than it wanders unsteered
	if float(checkpoint.record["half"]) > PLAIN_HALF:
		t.check(seen["touched"].is_empty(), "%s: it touches %s" % [at, seen["touched"]])
	t.check(seen["stray"] < STRAY, "%s: it is not pushed aside (%.1f)" % [at, seen["stray"]])
	t.check(seen["turn"] < TURNED, "%s: it is not turned (%.3f rad)" % [at, seen["turn"]])


## Note in `seen` how far `vehicle` is off `held` `(lane x, heading)` and each post its body of
## `size` overlaps.
func _watch(
	checkpoint: Checkpoint,
	vehicle: Node2D,
	size: Vector2,
	seen: Dictionary,
	held: Vector2,
) -> void:
	seen["stray"] = maxf(seen["stray"], absf(_own(checkpoint, vehicle).x - held.x))
	seen["turn"] = maxf(seen["turn"], absf(angle_difference(vehicle.global_rotation, held.y)))
	var body := _corners(vehicle, size)
	for name: String in ["motor_post_in", "motor_post_out"]:
		var post := checkpoint.get_node(name) as Node2D
		if seen["touched"].has(name):
			continue
		if not Geometry2D.intersect_polygons(body, _corners(post, post.get("size"))).is_empty():
			seen["touched"].append(name)


## The corners of a `size` rect about `node`, in the world.
func _corners(node: Node2D, size: Vector2) -> PackedVector2Array:
	var half := size * 0.5
	return node.global_transform * PackedVector2Array(
		[-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)],
	)


func _own(checkpoint: Checkpoint, body: Node2D) -> Vector2:
	return (checkpoint.record["frame"] as Transform2D).affine_inverse() * body.global_position
