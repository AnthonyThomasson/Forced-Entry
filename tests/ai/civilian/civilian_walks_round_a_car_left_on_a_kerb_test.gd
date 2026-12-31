extends GameTest
## V13 meets #346 (docs/civilians.md CV19): a civilian walks round a car or van left across a real
## kerb of a district: half on a sidewalk, half down in the road. The vehicle rests there on its
## wheels and is not shoved.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
const District := preload("res://tests/_worldgen/district_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
## Where each vehicle's middle stands, out from the walkway's line toward the road (px), and how
## it is turned from that way: a car nose to the block, a van along the road.
const STANDS := { &"car": [70.0, PI], &"van": [20.0, PI / 2.0] }
## How much of the walkway side is walked before and after the vehicle (px).
const RUN := 200.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walks round a car or van left across a kerb",
		"description": "A car and a van left half on a district's sidewalk and half in the road "
			+ "are walked round, and stay where they rest.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle", "kerb", "suspension"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"car", &"car", Vector2(-700, -700))
	s.vehicle(&"van", &"van", Vector2(-400, -700))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var graph := DistrictWalkways.of(district)
	for kind: StringName in STANDS:
		var spot := _spot(t, graph, kind)
		if not t.require(not spot.is_empty(), "premise: a side with room for the %s" % kind):
			return
		await _walk_round(t, kind, spot)


## A sidewalk side of the walkway with the road beside it, long enough, nothing solid where the
## `kind` is to stand: `{ edge, on, along, out }`, or empty.
func _spot(t: TestContext, graph: Dictionary, kind: StringName) -> Dictionary:
	var nodes: PackedVector2Array = graph["nodes"]
	var nav: NavWorld = t.world.match_handle.nav
	for edge in Walk.sidewalk_edges(graph):
		var a := nodes[edge.x]
		var b := nodes[edge.y]
		if a.distance_to(b) < 2.0 * RUN + 200.0:
			continue
		var along := a.direction_to(b)
		for out: Vector2 in [along.orthogonal(), -along.orthogonal()]:
			var spot := { "edge": edge, "on": a.lerp(b, 0.5), "along": along, "out": out }
			if _beside_road(t, spot) and _clear(nav, kind, spot):
				return spot
	return {}


## Whether the sidewalk ends within 90 px of the side on `spot`'s `out` way, at a road.
func _beside_road(t: TestContext, spot: Dictionary) -> bool:
	var streets := DistrictReads.get_district_street(t.world.district)
	var on: Vector2 = spot["on"]
	var out: Vector2 = spot["out"]
	var kerb := 0.0
	while kerb < 90.0 and District.covered(streets, on + out * kerb, "sidewalk"):
		kerb += 2.0
	var road := on + out * (kerb + 100.0)
	return (
		kerb >= 10.0 and kerb < 90.0
		and District.covered(streets, road) and not District.covered(streets, road, "sidewalk")
	)


## Whether nothing solid stands under or beside the footprint the `kind` would have at `spot`.
func _clear(nav: NavWorld, kind: StringName, spot: Dictionary) -> bool:
	var half: Vector2 = Street.OUTLINE[kind][0] + Vector2(6, 6)
	var xf := Transform2D(_heading(kind, spot), _middle(kind, spot))
	for x in 9:
		for y in 5:
			var at := xf * Vector2(lerpf(-half.x, half.x, x / 8.0), lerpf(-half.y, half.y, y / 4.0))
			if not nav.clear_of_furniture(at, 2.0):
				return false
	return true


func _middle(kind: StringName, spot: Dictionary) -> Vector2:
	return spot["on"] + spot["out"] * float(STANDS[kind][0])


func _heading(kind: StringName, spot: Dictionary) -> float:
	return (spot["out"] as Vector2).angle() + float(STANDS[kind][1])


## Park the `kind` at its spot, send the civilian along the side past it and watch.
func _walk_round(t: TestContext, kind: StringName, spot: Dictionary) -> void:
	var v := t.vehicle(kind) as Node2D
	if not await _park(t, kind, spot):
		return
	var from := v.global_position
	var along: Vector2 = spot["along"]
	var on: Vector2 = spot["on"]
	var civ := t.actor(&"civ")
	civ.global_position = on - along * RUN
	t.controller(&"civ", &"head_for").head_for(spot["edge"].x, spot["edge"].y)
	var near := [INF]
	var look := func() -> bool:
		near[0] = minf(near[0], _gap(v, civ.global_position))
		var gone: Vector2 = civ.global_position - on
		return gone.dot(along) > RUN * 0.6 and absf(gone.dot(spot["out"])) < CivilianTuning.stray
	var done: bool = await t.until(look, 30.0)
	t.check(done, "round the %s and back onto the side (at %s)" % [kind, civ.global_position])
	t.check(near[0] > Cars.AGAINST, "never against the %s (%.1f px)" % [kind, near[0]])
	t.check(v.global_position.distance_to(from) < 3.0, "without shoving the %s" % kind)
	# out of the way, onto the ground near the origin
	civ.global_position = on - along * RUN
	await VehicleRide.move_vehicle(t, v, Vector2(-700, -700), 0.0)


## Stand the `kind` across the kerb at `spot` and let it rest. True when it lies across.
func _park(t: TestContext, kind: StringName, spot: Dictionary) -> bool:
	var v := t.vehicle(kind) as Node2D
	await VehicleRide.move_vehicle(t, v, _middle(kind, spot), _heading(kind, spot))
	await t.seconds(3.0)
	var felt: PackedFloat64Array = Street.suspension(v).get(&"ground")
	if not t.require(
		_has_height(felt, Street.ROAD) and _has_height(felt, Street.PAVEMENT),
		"premise: the %s lies across the kerb, its wheels feel %s" % [kind, felt],
	):
		return false
	t.check(Street.asleep(v) and not v.is_physics_processing(), "the %s rests there" % kind)
	return true


## The gap (px) from `at` to the outline of `v`.
func _gap(v: Node2D, at: Vector2) -> float:
	var hull := Bays.hull(v)
	var gap := INF
	for i in hull.size():
		var near := Geometry2D.get_closest_point_to_segment(
			at,
			hull[i],
			hull[(i + 1) % hull.size()],
		)
		gap = minf(gap, near.distance_to(at))
	return gap


## Whether one of the floors its wheels feel is at `height` px.
func _has_height(felt: PackedFloat64Array, height: float) -> bool:
	return Array(felt).any(func(f: float) -> bool: return absf(f - height) < 0.1)
