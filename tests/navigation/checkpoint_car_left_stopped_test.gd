extends GameTest
## Ticket #344 rule 3 with #346's vehicle holes (`docs/vehicles.md` V10): a car left stopped at a
## checkpoint (on the street in front of its opening, across the walkers' crossing to its gate, and
## waiting at its arm) is a hole in the nav map, which opens no route past the outer street, and a
## civilian still walks by the nav map round the one on the crossing to the gate, through it and
## back.

const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")
const Floor := preload("res://tests/_navigation/vehicle_floor_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SEED := 7
## How far past the street's edge a route's end may lie (px): a rounding.
const SLACK := 1.0


func describe() -> Dictionary:
	return {
		"name": "A car left at a checkpoint opens no way and shuts no gate",
		"description": "Cars left in front of each opening, across the walkers' crossing and at "
			+ "each arm: the street under them is carved, no route leads past the street, and a "
			+ "civilian walks round the car to the gate, through it and back.",
		"tags": ["navigation", "district", "checkpoint", "vehicle", "gate"],
		"timeout": 180.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	for i in WorldGenCheckpointConfig.count:
		s.vehicle(_id("street", i), &"car", Vector2(i * 300.0, -40_000.0))
		s.vehicle(_id("arm", i), &"car", Vector2(i * 300.0, -40_400.0))
		s.vehicle(_id("way", i), &"car", Vector2(i * 300.0, -40_800.0))
	s.actor(&"walker", &"puppet", Vector2(0, -60), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var district := t.world.get("district") as Node2D
	var map := NavWorld.map_of(t.world)
	if not t.require(await t.until(func(): return NavBuilder.ready(map), 10.0), "the map is baked"):
		return
	var built := Ways.standing(district)
	if not t.require(built.size() == WorldGenCheckpointConfig.count, "its checkpoints stand"):
		return
	var under: Array[Vector2] = []
	for i in built.size():
		under.append_array(await _leave_cars(t, built[i].record, i))
	var carved := func() -> bool:
		return under.all(func(at: Vector2) -> bool: return Floor.carved(t, at))
	if not t.require(await t.until(carved, 12.0), "the street under each car left there is carved"):
		return
	for i in built.size():
		var checkpoint: Checkpoint = built[i]
		_no_route_past(t, map, checkpoint.record)
		await _round_the_car(t, map, checkpoint, t.vehicle(_id("way", i)) as Node2D)


## Where the walkers' way from their walkway node crosses the middle of the outer road's driving
## lanes (where a car coming in joins the street).
func _on_the_road(record: Dictionary) -> Vector2:
	var frame: Transform2D = record["frame"]
	var own := frame.affine_inverse()
	var node: Vector2 = own * (record["points"]["people"]["join"] as Vector2)
	var road: Vector2 = own * (record["points"]["cars"]["join"] as Vector2)
	return frame * Vector2(node.x, road.y)


## The civilian walks from the walkway node round `car` to the street's edge by the nav map, over to
## the gate by the link's own way, through it and back again.
func _round_the_car(t: TestContext, map: RID, checkpoint: Checkpoint, car: Node2D) -> void:
	var record := checkpoint.record
	var at := "place %d" % record["place"]
	var link: PackedVector2Array = record["link"]["path"]
	var node: Vector2 = record["points"]["people"]["join"]
	var edge := _edge(record)
	var body := car.global_transform * VehicleConfig.outline_of(car.row)
	if not t.require(_crosses(node, edge, body), "premise %s: the car is in the walkers' way" % at):
		return
	var way := NavBuilder.route(map, node, edge)
	t.check(not _through(way, body), "%s: the route goes round the car" % at)
	var walker := t.actor(&"walker") as Node2D
	walker.global_position = node
	await t.frames(3)
	var there: Array = Array(way) + [link[1], link[0]]
	if not await _walk(t, there, "%s: the walker gets to the gate" % at):
		return
	t.check(checkpoint.gate.request_open(walker), "%s: the gate opens" % at)
	await t.seconds(1.2)
	var through := [record["points"]["people"]["gate_in"], link[0]]
	if not await _walk(t, through, "%s: the walker goes through" % at):
		return
	there = [link[1]] + Array(NavBuilder.route(map, edge, node))
	await _walk(t, there, "%s: the walker gets back" % at)
	t.puppet(&"walker").stop()
	walker.global_position = Ways.PARKED


## Just inside the street's edge, where the walkers' way leaves the baked area for the gate.
func _edge(record: Dictionary) -> Vector2:
	var frame: Transform2D = record["frame"]
	var turn: Vector2 = record["link"]["path"][1]
	return frame * Vector2((frame.affine_inverse() * turn).x, 1.0)


func _through(way: PackedVector2Array, body: PackedVector2Array) -> bool:
	for i in way.size() - 1:
		if _crosses(way[i], way[i + 1], body):
			return true
	return false


## Walk the walker to each of `points` in turn; whether it reached them all.
func _walk(t: TestContext, points: Array, what: String) -> bool:
	var walker := t.actor(&"walker") as Node2D
	for point: Vector2 in points:
		t.puppet(&"walker").walk_to(point)
		var there := await t.until(
			func(): return walker.global_position.distance_to(point) < 8.0, 8.0,
		)
		if not there:
			t.check(
				false,
				"%s (stopped at %v, short of %v)" % [what, walker.global_position, point],
			)
			return false
	t.check(true, what)
	return true


func _crosses(from: Vector2, to: Vector2, body: PackedVector2Array) -> bool:
	for i in body.size():
		var next := body[(i + 1) % body.size()]
		if Geometry2D.segment_intersects_segment(from, to, body[i], next) != null:
			return true
	return false


## Leave checkpoint `i`'s three cars stopped: astride the street's edge in the lane in, waiting at
## the arm in the lane out, and lengthwise across the walkers' way over the outer road. The points
## on the street that the first and the last cover.
func _leave_cars(t: TestContext, record: Dictionary, i: int) -> Array[Vector2]:
	var frame: Transform2D = record["frame"]
	var heading: float = (record["outward"] as Vector2).angle()
	var street := frame * Vector2(-float(record["half"]) * 0.5, 0.0)
	var crossing := _on_the_road(record)
	for place: Array in [
		["street", street, heading],
		["arm", record["points"]["cars"]["wait_out"], heading],
		["way", crossing, frame.x.angle()],
	]:
		var car := t.vehicle(_id(place[0], i)) as Node2D
		await VehicleRide.move_vehicle(t, car, place[1], place[2])
	return [street, crossing]


## In the checkpoint's own frame -y leads out of the district and 0 is the outer street's edge, so
## no route's end may have a negative y.
func _no_route_past(t: TestContext, map: RID, record: Dictionary) -> void:
	var own: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var from: Vector2 = record["points"]["cars"]["join"]
	for goal: Array in [
		["cars", "appear"], ["cars", "wait_in"], ["cars", "wait_out"],
		["people", "appear"], ["people", "gate_in"], ["people", "gate_out"],
	]:
		var way := NavBuilder.route(map, from, record["points"][goal[0]][goal[1]])
		var end: Vector2 = way[way.size() - 1]
		t.check(
			(own * end).y >= -SLACK,
			"place %d: the route to %s %s ends %.0f px past the street" % [
				record["place"], goal[0], goal[1], -(own * end).y,
			],
		)


func _id(where: String, i: int) -> StringName:
	return StringName("%s_%d" % [where, i])
