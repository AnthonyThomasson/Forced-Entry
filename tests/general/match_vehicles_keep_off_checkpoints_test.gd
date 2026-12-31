extends GameTest
## Ticket #344 with #346's parked vehicles (`docs/vehicles.md` V9): with every end of the roads
## between blocks open and every bay filled, no parked vehicle stands on a checkpoint's ground, past
## the outer street, where a car or a walker waits or joins the streets, or on the walkers' link.

const MainProbe := preload("res://tests/_main/main_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const SEEDS := [3, 7, 135]
const CHECKPOINTS := 8
## More than any district has bays.
const ALL := 10_000
## Half the widest vehicle (a van's), and a walker's radius (px).
const WIDE := 63.0
const WALKER := 14.0


func describe() -> Dictionary:
	return {
		"name": "No vehicle is parked at a checkpoint",
		"description": "Matches over several seeds, eight checkpoints and every bay filled: their "
			+ "ground, waiting points, street joins and walkers' links are free of vehicles.",
		"tags": ["setup", "match", "vehicle", "parking", "district", "checkpoint"],
		"timeout": 200.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.von_down()
	s.set_static(WorldGenCheckpointConfig, &"count", CHECKPOINTS)


func run(t: TestContext) -> void:
	for seed_value: int in SEEDS:
		var viewport := MainProbe.viewport(t)
		var world := Node2D.new()
		viewport.add_child(world)
		var handle: MatchHandle = await MatchBuilder.build(
			MatchBuilder.spec({
				"seed": seed_value, "vehicles": ALL, "wait_nav": false,
				"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 0,
			}),
			world,
		)
		_check(t, handle, "seed %d" % seed_value)
		viewport.queue_free()
		await t.frames(3)


func _check(t: TestContext, handle: MatchHandle, at: String) -> void:
	var records := DistrictReads.get_checkpoints(handle.district)
	var vehicles: Array = handle.vehicles()
	if not t.require(records.size() == CHECKPOINTS and vehicles.size() > 20,
			"%s: %d checkpoints, %d vehicles" % [at, records.size(), vehicles.size()]):
		return
	var ground: Array = []
	for checkpoint: Dictionary in DistrictReads.get_checkpoint_ground(handle.district):
		for floor_piece: Dictionary in checkpoint["floors"]:
			ground.append(floor_piece["rect"])
	t.check(ground.size() >= CHECKPOINTS, "%s: the checkpoints have ground" % at)
	var found: Array[String] = []
	for vehicle: Node2D in vehicles:
		var body := Bays.hull(vehicle)
		for rect: Rect2 in ground:
			if not Geometry2D.intersect_polygons(body, _corners(rect)).is_empty():
				found.append("%s on checkpoint ground" % vehicle.name)
		for record: Dictionary in records:
			found.append_array(_at_a_checkpoint(vehicle, body, record))
	t.expect_eq(found, [], "%s: no vehicle at a checkpoint" % at)


## What `vehicle` (its outline `body`) is in the way of at the checkpoint of `record`.
func _at_a_checkpoint(
	vehicle: Node2D,
	body: PackedVector2Array,
	record: Dictionary,
) -> Array[String]:
	var out: Array[String] = []
	var own: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	for point: Vector2 in body:
		var in_own := own * point
		if in_own.y < 0.0 and in_own.x > record["left"] and in_own.x < record["right"]:
			out.append("%s past the street at place %d" % [vehicle.name, record["place"]])
			break
	for group: Array in [["cars", WIDE], ["people", WALKER]]:
		out.append_array(_on_points(vehicle, record, group[0], group[1]))
	if _on_the_link(vehicle, record["link"]["path"]):
		out.append("%s on the link of place %d" % [vehicle.name, record["place"]])
	return out


## Which of the `who` points of `record` `vehicle` comes within `room` px of.
func _on_points(vehicle: Node2D, record: Dictionary, who: String, room: float) -> Array[String]:
	var out: Array[String] = []
	var points: Dictionary = record["points"][who]
	for key: String in points:
		if Bays.gap(vehicle, points[key]) < room:
			out.append("%s on %s %s of place %d" % [vehicle.name, who, key, record["place"]])
	return out


## Whether `vehicle` comes within a walker of the walkers' way `path`.
func _on_the_link(vehicle: Node2D, path: PackedVector2Array) -> bool:
	for i in path.size() - 1:
		for step in 21:
			if Bays.gap(vehicle, path[i].lerp(path[i + 1], step / 20.0)) < WALKER:
				return true
	return false


func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
