extends GameTest
## Security checkpoints (#344), the published points: where people and cars appear and disappear
## (under the tunnel's roof), wait, pass the gate and join the streets, each on a floor, traffic
## keeping right; and the link from the gate to a walkway node over a painted crossing. The walkway
## graph itself is that of a district without checkpoints. Read through
## `DistrictReads.get_checkpoints` and `get_checkpoint_ground`, `DistrictWalkways.of` and a floor's
## `StreetMarks.laid`.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const SEEDS := [1, 2, 3, 4]
const PEOPLE := ["appear", "disappear", "gate_in", "gate_out", "join"]
const CARS := ["appear", "disappear", "wait_in", "wait_out", "join", "leave"]
## An arm's post's half depth, how far a gate's leaf swings (px).
const POST_HALF := 11.0
const LEAF := 44.0
## How far apart the points sampled along a link are (px).
const STEP := 4.0
## A walker's room beside the booth (px).
const WALKER_ROOM := 14.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint publishes points on its floors and a walkers' link over a crossing",
		"description": "Appear and disappear lie under the roof, cars keep right, the waits are "
			+ "clear of the arm and gate, the link reaches a walkway node over painted asphalt, "
			+ "and the walkway graph is unchanged.",
		"tags": ["worldgen", "district", "checkpoint", "walkway"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.set_static(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)


func run(t: TestContext) -> void:
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		for district_seed: int in SEEDS:
			await _check_seed(t, district_seed, "seed %d, side %d" % [district_seed, side])


func _check_seed(t: TestContext, district_seed: int, at: String) -> void:
	var graph_before := await _closed_graph(t, district_seed)
	var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
	var graph := DistrictWalkways.of(district)
	t.check(graph == graph_before, "%s: the walkway graph changed" % at)
	var streets := DistrictReads.get_district_street(district)
	var records := DistrictReads.get_checkpoints(district)
	var ground := DistrictReads.get_checkpoint_ground(district)
	var floors: Array = streets.duplicate()
	for one: Dictionary in ground:
		floors.append_array(one["floors"])
	var around := { "graph": graph, "floors": floors, "painted": _crossings(floors) }
	t.check(records.size() == Checkpoints.PLACES, "%s: %d records" % [at, records.size()])
	for i in records.size():
		var record: Dictionary = records[i]
		var name := "%s, place %d" % [at, record["place"]]
		if not _check_keys(t, name, record):
			continue
		_check_on_floors(t, name, record, ground[i]["floors"], streets)
		_check_places(t, name, record)
		_check_link(t, name, record, around)
	district.queue_free()
	await t.frames(2)


## The walkway graph of the district of `district_seed` with its ring closed.
func _closed_graph(t: TestContext, district_seed: int) -> Dictionary:
	StaticLedger.override(WorldGenCheckpointConfig, &"enabled", false)
	var closed := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
	var graph := DistrictWalkways.of(closed)
	closed.queue_free()
	await t.frames(2)
	StaticLedger.override(WorldGenCheckpointConfig, &"enabled", true)
	return graph


## The painted crossing strips of `floors`, world space.
func _crossings(floors: Array) -> Array:
	var out: Array = []
	for piece: Dictionary in floors:
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer == null:
			continue
		for mark: Rect2 in layer.laid("crossing"):
			out.append(Rect2(piece["node"].global_position + mark.position, mark.size))
	return out


func _check_keys(t: TestContext, at: String, record: Dictionary) -> bool:
	var people: Array = record.get("points", {}).get("people", {}).keys()
	var cars: Array = record.get("points", {}).get("cars", {}).keys()
	people.sort()
	cars.sort()
	var want_people := PEOPLE.duplicate()
	var want_cars := CARS.duplicate()
	want_people.sort()
	want_cars.sort()
	return t.check(people == want_people and cars == want_cars and record.has("link"),
		"%s: people %s, cars %s" % [at, people, cars])


## The points past the street's edge lie on the checkpoint's floors, those that join the streets on
## the district's: walkers on pavement, cars on asphalt.
func _check_on_floors(
	t: TestContext,
	at: String,
	record: Dictionary,
	own: Array,
	streets: Array,
) -> void:
	for who: String in ["people", "cars"]:
		var points: Dictionary = record["points"][who]
		var kind := "sidewalk" if who == "people" else "street"
		for key: String in points:
			var on := streets if key in ["join", "leave"] else own
			t.check(District.covered(on, points[key], kind),
				"%s: %s %s at %s is on no %s" % [at, who, key, points[key], kind])


## Where each point lies in the checkpoint's own frame: under the roof, on the side traffic keeps,
## clear of the arm and the gate.
func _check_places(t: TestContext, at: String, record: Dictionary) -> void:
	var back: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var people: Dictionary = {}
	var cars: Dictionary = {}
	for key: String in PEOPLE:
		people[key] = back * (record["points"]["people"][key] as Vector2)
	for key: String in CARS:
		cars[key] = back * (record["points"]["cars"][key] as Vector2)
	var mouth: float = record["mouth_y"]
	var end: float = record["end_y"]
	var half := _longest() * 0.5
	for key: String in ["appear", "disappear"]:
		var car: Vector2 = cars[key]
		t.check(car.y + half < mouth and car.y - half > end,
			"%s: a car's %s at %s is not under the roof" % [at, key, car])
		var walker: Vector2 = people[key]
		t.check(walker.y < mouth and walker.y > end,
			"%s: a walker's %s at %s is not under the roof" % [at, key, walker])
	for key: String in ["appear", "wait_in", "join"]:
		t.check(cars[key].x < 0.0 and cars[key].x > -record["half"],
			"%s: cars coming in are at x %.0f (%s)" % [at, cars[key].x, key])
	for key: String in ["disappear", "wait_out", "leave"]:
		t.check(cars[key].x > 0.0 and cars[key].x < record["half"],
			"%s: cars going out are at x %.0f (%s)" % [at, cars[key].x, key])
	_check_waits(t, at, record, cars)
	var gate: Dictionary = record["gate"]
	for key: String in ["gate_in", "gate_out"]:
		var spot: Vector2 = people[key]
		t.check(spot.x > gate["from"] and spot.x < gate["to"], "%s: %s at %s" % [at, key, spot])
	t.check(people["gate_in"].y < gate["y"] - LEAF, "%s: gate_in %s" % [at, people["gate_in"]])
	t.check(people["gate_out"].y > gate["y"] and people["gate_out"].y < 0.0,
		"%s: gate_out %s" % [at, people["gate_out"]])


## The longest vehicle standing at either wait point is wholly in the checkpoint, past the street's
## edge and short of the tunnel's mouth, and clear of the arm's post, short of the arm.
func _check_waits(t: TestContext, at: String, record: Dictionary, cars: Dictionary) -> void:
	var half := _longest() * 0.5
	var arm: float = record["arm_y"]
	var mouth: float = record["mouth_y"]
	var out: Vector2 = cars["wait_out"]
	t.check(out.y + half < 0.0 and out.y - half > arm + POST_HALF,
		"%s (%s): a van going out waits at %s, from y %.0f to %.0f" % [
			at, record["outward"], out, out.y - half, out.y + half,
		])
	var into: Vector2 = cars["wait_in"]
	t.check(into.y - half > mouth and into.y + half < arm - POST_HALF,
		"%s (%s): a van coming in waits at %s, from y %.0f to %.0f" % [
			at, record["outward"], into, into.y - half, into.y + half,
		])


## The length (px) of the longest vehicle there is.
func _longest() -> float:
	var out := 0.0
	for kind: StringName in VehicleConfig.kinds:
		out = maxf(out, (VehicleConfig.kinds[kind]["size"] as Vector2).x)
	return out


## The link goes from the gate to a walkway node on the booth's side, over floors, its asphalt
## painted as a crossing, clear of the booth. `around` is `{ graph, floors, painted }`.
func _check_link(t: TestContext, at: String, record: Dictionary, around: Dictionary) -> void:
	var node: int = record["link"]["node"]
	var path: PackedVector2Array = record["link"]["path"]
	var nodes: PackedVector2Array = around["graph"]["nodes"]
	if not t.check(node >= 0 and node < nodes.size() and path.size() >= 2,
			"%s: node %d, %d points" % [at, node, path.size()]):
		return
	var people: Dictionary = record["points"]["people"]
	t.check(path[0] == people["gate_out"] and path[path.size() - 1] == nodes[node]
			and people["join"] == nodes[node],
		"%s: the path %s does not run from the gate to node %d" % [at, path, node])
	var back := (record["frame"] as Transform2D).affine_inverse()
	t.check(signf((back * nodes[node]).x) == float(record["side"]),
		"%s: node %d is across the road from the gate" % [at, node])
	var walked := _walk(path, around)
	t.check(walked["bare"] == 0, "%s: %d points of the path are on no floor" % [at, walked["bare"]])
	t.check(walked["asphalt"] > 0 and walked["unpainted"] == 0,
		"%s: %d of the %d points on asphalt are unpainted" % [
			at, walked["unpainted"], walked["asphalt"],
		])
	var booth: Rect2 = (record["booth"] as Rect2).grow(WALKER_ROOM)
	var blocked := (walked["points"] as Array).filter(
		func(p: Vector2) -> bool: return booth.has_point(back * p),
	)
	t.check(blocked.is_empty(), "%s: the path runs into the booth" % at)


## The points sampled along `path` and what they lie on: `{ points, bare, asphalt, unpainted }`, the
## last three counts of those on no floor, on asphalt, and on asphalt no crossing paints.
func _walk(path: PackedVector2Array, around: Dictionary) -> Dictionary:
	var out := { "points": _sampled(path), "bare": 0, "asphalt": 0, "unpainted": 0 }
	var painted: Array = around["painted"]
	for p: Vector2 in out["points"]:
		var under := District.piece_at(around["floors"], p)
		if under.is_empty():
			out["bare"] += 1
		elif under["kind"] == "street":
			out["asphalt"] += 1
			if not painted.any(func(r: Rect2) -> bool: return r.grow(0.5).has_point(p)):
				out["unpainted"] += 1
	return out


## The points every `STEP` px along `path`.
func _sampled(path: PackedVector2Array) -> Array:
	var out: Array = []
	for i in path.size() - 1:
		var steps := ceili(path[i].distance_to(path[i + 1]) / STEP)
		for n in steps + 1:
			out.append(path[i].lerp(path[i + 1], float(n) / steps))
	return out
