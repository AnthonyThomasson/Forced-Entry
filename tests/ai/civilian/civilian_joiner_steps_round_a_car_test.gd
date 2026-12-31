extends GameTest
## #345 meets #346 (docs/civilians.md CV17 to CV19): a civilian who joins a match walks round a
## stopped car as the starting crowd does, and one that leaves while going round it leaves nothing
## behind and the car where it was. Walked on a ground of the test's own, laid in a district's
## parking lot and handed to the crowd as the one it joins people to.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
## A car (220 long) nose to the tower across the sidewalk: its front at y = -40.
const CAR_ACROSS := Vector2(0, 70)
const STARTING := 6


func describe() -> Dictionary:
	return {
		"name": "A civilian who joins walks round a parked car, and leaves clean",
		"description": "Joined beside a car left across the sidewalk it goes round by the road; "
			+ "another leaves half way round: nothing of it is left and the car stands.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": STARTING },
	)
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	var car: Node2D = await Cars.park(t, at, &"car", CAR_ACROSS, -PI / 2.0)
	handle.crowd._ground = Cars.ring(at)
	await t.seconds(1.0)
	await _walks_round(t, at)
	await _leaves_half_way(t, at, car)


## Joined west of the car it passes the car's tail by the road and comes back onto the line.
func _walks_round(t: TestContext, at: Transform2D) -> void:
	var civ := _join(t, at)
	if not t.require(civ != null, "one joins"):
		return
	var back := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, back, 25.0)
	t.check(seen["done"], "past the car and back (at %s)" % Ground.local(at, civ))
	t.check(seen["far"] > 180.0, "round its tail by the road (%.0f)" % seen["far"])
	t.check(seen["west"] < 20.0, "without turning back (%.0f)" % seen["west"])
	t.check(seen["near"] > Cars.ROUNDING, "well clear of it (%.1f)" % seen["near"])
	t.check(seen["moved"] < 3.0, "without shoving it (%.1f)" % seen["moved"])
	t.world.match_handle.crowd.leave(civ)
	await t.seconds(0.5)


## One taken out while it is out in the road going round: every count is as before it joined.
func _leaves_half_way(t: TestContext, at: Transform2D, car: Node2D) -> void:
	var handle: MatchHandle = t.world.match_handle
	var before := _counts(t)
	var parked := car.global_position
	var civ := _join(t, at)
	if not t.require(civ != null, "another joins"):
		return
	var id := civ.get_instance_id()
	var out := func() -> bool: return Ground.local(at, civ).y > CivilianTuning.stray + 40.0
	if not t.require(await t.until(out, 15.0), "premise: it is out going round the car"):
		return
	handle.crowd.leave(civ)
	await t.seconds(0.5)
	t.check(not is_instance_valid(civ), "its node is freed")
	var after := _counts(t)
	for what: String in before:
		t.expect_eq(after[what], before[what], what)
	t.check(WorldRng.order_of(id) >= WorldRng.GONE, "its spawn order is forgotten")
	t.check(car.global_position.distance_to(parked) < 1.0, "the car stands where it did")
	t.expect_eq(handle.nav.stopped_vehicles()["outlines"].size(), 1, "and is still carved")


## A civilian joined west of the car, walking the ring's side along the road toward +x.
func _join(t: TestContext, at: Transform2D) -> Node2D:
	var civ: Node2D = t.world.match_handle.crowd.join(at * Vector2(-125, 17))
	if civ != null:
		civ.get_node(^"CivilianController").head_for(0, 1)
	return civ


## What must not grow. The nodes are the whole process's but for the `Sound` autoload's voices.
func _counts(t: TestContext) -> Dictionary:
	var handle: MatchHandle = t.world.match_handle
	var voices := t.world.get_tree().root.get_node(^"Sound").find_children("*", "", true, false)
	return {
		"listed": handle.crowd.civilians.size(),
		"characters": t.world.get_tree().get_nodes_in_group(&"characters").size(),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - voices.size(),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"twins": handle.twins.bodies().size(),
		"taken spots": handle.crowd._spots._taken.size(),
		"queued searches": Search._queue.size(),
	}
