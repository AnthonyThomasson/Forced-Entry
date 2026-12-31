extends GameTest
## #346, docs/civilians.md: a stopped car or van that seals a sidewalk or a crossing is walked
## round: off toward the road, past its end and back, never against it. A side sealed without any
## vehicle keeps the turn-back rule, a van in a curb bay beside the sidewalk changes nothing, and
## the way back to the walkway goes round a vehicle too. Walked on grounds of the test's own, laid
## in a district's parking lot.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
const Controller := preload("res://scenes/ai/civilian/civilian_controller.gd")
## A car (220 long) and a van (260 long) nose to the tower: their fronts at y = -40.
const CAR_ACROSS := Vector2(0, 70)
const VAN_ACROSS := Vector2(0, 90)
## Two lamp-like solids in one: across the whole of what a walker strays to.
const SEAL := Rect2(-20, -60, 20, 105)


func describe() -> Dictionary:
	return {
		"name": "A civilian walks round a parked car or van",
		"description": "A car or van left across a sidewalk or a crossing is gone round by the "
			+ "road; a side sealed by lamps still turns the walker back.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 150.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))
	s.vehicle(&"van", &"van", Vector2(-3000, -2600))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await _across_the_sidewalk(t, at, &"car", CAR_ACROSS)
	await _across_the_sidewalk(t, at, &"van", VAN_ACROSS)
	await _across_a_crossing(t, at, &"car", Vector2.ZERO)
	await _across_a_crossing(t, at, &"van", Vector2.ZERO)
	await _sealed_without_it(t, at)
	await _in_a_curb_bay(t, at)
	await _by_one_that_narrows_it(t, at)
	await _on_a_corner(t, at)
	await _on_the_way_back(t, at)


## Nose to the tower across the sidewalk: round its tail by the road, and back onto the line.
func _across_the_sidewalk(
	t: TestContext,
	at: Transform2D,
	id: StringName,
	spot: Vector2,
) -> void:
	await Cars.park(t, at, id, spot, -PI / 2.0)
	var ground := Cars.ring(at)
	t.check(
		not Controller.shut_in(ground, at * Vector2(-100, 0)), "%s: no one is shut in by it" % id)
	var civ := Cars.send(t, at, &"civ", ground, -125.0)
	var back := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, back, 25.0)
	var what := "the %s across the sidewalk" % id
	t.check(seen["done"], "%s: past it and back (at %s)" % [what, Ground.local(at, civ)])
	t.check(seen["far"] > 180.0, "%s: round its tail by the road (%.0f)" % [what, seen["far"]])
	t.check(seen["low"] > -CivilianTuning.stray - 1.0, "%s: never toward the block" % what)
	t.check(seen["west"] < 20.0, "%s: without turning back (%.0f)" % [what, seen["west"]])
	t.check(seen["near"] > Cars.ROUNDING, "%s: well clear of it (%.1f)" % [what, seen["near"]])
	t.check(seen["moved"] < 3.0, "%s: without shoving it (%.1f)" % [what, seen["moved"]])
	await Cars.clear_off(t, at, id)


## Lying along the road across a crossing: round one of its ends.
func _across_a_crossing(
	t: TestContext,
	at: Transform2D,
	id: StringName,
	spot: Vector2,
) -> void:
	await Cars.park(t, at, id, spot, -PI / 2.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at, [0, 1]), -125.0)
	var back := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.crossing_off.y + 1.0
	var seen: Dictionary = await Cars.watch(t, at, civ, back, 25.0)
	var what := "the %s across the crossing" % id
	t.check(seen["done"], "%s: past it (at %s)" % [what, Ground.local(at, civ)])
	t.check(maxf(seen["far"], -seen["low"]) > 110.0, "%s: round an end" % what)
	t.check(seen["west"] < 20.0, "%s: without turning back (%.0f)" % [what, seen["west"]])
	t.check(seen["near"] > Cars.ROUNDING, "%s: well clear of it (%.1f)" % [what, seen["near"]])
	await Cars.clear_off(t, at, id)


## Lamps alone seal the side, a car standing on the road beyond: heading at them it does not go out
## into the road, and at the corner it does not choose that side.
func _sealed_without_it(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", Vector2(0, 150), 0.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at, [0, 0], [SEAL]), -125.0)
	var on := func(p: Vector2) -> bool: return p.x > -40.0
	var seen: Dictionary = await Cars.watch(t, at, civ, on, 10.0)
	t.check(
		seen["done"] and seen["far"] < CivilianTuning.stray + 2.0,
		"sealed by lamps: never over the curb (%.0f)" % seen["far"],
	)
	civ.global_position = at * Vector2(-130, -90)
	t.controller(&"civ", &"head_for").head_for(3, 0)
	await t.until(func() -> bool: return Ground.local(at, civ).y > -30.0, 8.0)
	var back := func(p: Vector2) -> bool: return p.y < -90.0
	seen = await Cars.watch(t, at, civ, back, 10.0)
	t.check(seen["done"], "sealed by lamps: back from the corner (at %s)" % Ground.local(at, civ))
	await Cars.clear_off(t, at, &"car")


## A van in a bay along the curb beside the sidewalk: the walker keeps its way.
func _in_a_curb_bay(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"van", Vector2(0, 113), 0.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	var past := func(p: Vector2) -> bool: return p.x > Cars.PAST
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 15.0)
	t.check(seen["done"], "a van at the curb: walked by")
	t.check(
		seen["far"] < 24.0 and seen["low"] > 10.0,
		"a van at the curb: not pushed about (%.0f to %.0f)" % [seen["low"], seen["far"]],
	)
	await Cars.clear_off(t, at, &"van")


## A car along the curb that reaches into the sidewalk: the walker steps in and walks by it.
func _by_one_that_narrows_it(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", Vector2(0, 81), 0.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	var past := func(p: Vector2) -> bool: return p.x > 60.0
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 15.0)
	t.check(seen["done"], "a car that narrows it: walked by")
	t.check(seen["near"] > Cars.PASSING, "a car that narrows it: not brushed (%.1f)" % seen["near"])
	t.check(seen["far"] < 24.0, "a car that narrows it: not by the road (%.0f)" % seen["far"])
	await Cars.clear_off(t, at, &"car")


## Standing on a corner of the ring: walked round, and on along the next side. Though it pauses at
## every node, it does not stop out in the road.
func _on_a_corner(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", Vector2(Cars.HALF, 0), 0.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	StaticLedger.override(CivilianTuning, &"pause_chance", 1.0)
	var stands := [0]
	var round_it := func(p: Vector2) -> bool:
		if civ.movement.velocity.length() < 2.0 and _off_the_ring(p) > CivilianTuning.stray + 2.0:
			stands[0] += 1
		return p.y < -100.0 and p.x > 60.0
	var seen: Dictionary = await Cars.watch(t, at, civ, round_it, 30.0)
	t.check(seen["done"], "a car on the corner: round it (at %s)" % Ground.local(at, civ))
	t.check(stands[0] < 10, "a car on the corner: not stopping in the road (%d frames)" % stands[0])
	t.check(seen["near"] > Cars.AGAINST, "a car on the corner: never against it (%.1f)"
			% seen["near"])
	await Cars.clear_off(t, at, &"car")


## Off the walkway with a car straight between it and the nearest sidewalk: round it, not into it.
func _on_the_way_back(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", Vector2(0, 110), 0.0)
	var civ := Ground.put(t, &"civ", Cars.ring(at), at * Vector2(0, 230), 1)
	var on := func(p: Vector2) -> bool: return absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, on, 20.0)
	t.check(seen["done"], "the way back: onto the sidewalk (at %s)" % Ground.local(at, civ))
	t.check(seen["near"] > Cars.AGAINST, "the way back: never against it (%.1f)" % seen["near"])
	await Cars.clear_off(t, at, &"car")


## How far (px) `p` is from the ring's nearest side.
func _off_the_ring(p: Vector2) -> float:
	var corners := [
		Vector2(-Cars.HALF, 0), Vector2(Cars.HALF, 0),
		Vector2(Cars.HALF, -Cars.DEEP), Vector2(-Cars.HALF, -Cars.DEEP),
	]
	var out := INF
	for i in corners.size():
		var near := Geometry2D.get_closest_point_to_segment(p, corners[i], corners[(i + 1) % 4])
		out = minf(out, near.distance_to(p))
	return out
