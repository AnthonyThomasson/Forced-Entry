extends GameTest
## #345, docs/civilians.md CV18: a civilian leaves a match in progress, whatever it is doing: calm,
## searching for a spot, running, hidden, walking out of a tower, or dead. It is off the crowd's
## list at once, its spot and its search are let go, and its node, twin and spawn order go; another
## can then take the spot. Leaving again, or a character that is not the crowd's, does nothing.
## Re-pinned for #343: the road south of the house's block is 340 px, not 200, so `SOUTH` and
## `SOUTH_GUNMAN` lie 140 px further south.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
const Crowd := preload("res://scenes/ai/civilian/civilian_crowd.gd")
const State := preload("res://scenes/ai/civilian/civilian_flight.gd").State
## On the house's north sidewalk, and the gunman along it: the spot taken is outdoors.
const NORTH := Vector2(-200, -800)
const NORTH_GUNMAN := Vector2(250, -800)
## Before a tower's front door and the gunman across the road, as
## `civilian_flees_a_shot_walking_out`: the spot taken is inside.
const SOUTH := Vector2(-86, 1040)
const SOUTH_GUNMAN := Vector2(-86, 1230)
## Out of earshot of both.
const AWAY := Vector2(9000, 9000)
## How far off (px) a spot is looked for: short of any tower's room from `NORTH`.
const REACH := 300.0
## A civilian stops within this (px) of its spot.
const APART := 12.0
const SHOTS := 12


func describe() -> Dictionary:
	return {
		"name": "A civilian leaves the match whatever it is doing",
		"description": "Civilians join and leave while calm, searching, running, hidden, walking "
			+ "out and dead: each is gone for good, its spot free for another; a second leave, and "
			+ "a stranger's, do nothing.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# SOUTH is a coordinate of the district with straight parking lots and no curbside parking.
	s.switch(&"worldgen.lot_angles", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.set_static(CivilianFlightTuning, &"search_radius", REACH)
	s.set_static(CivilianFlightTuning, &"quiet_time", 60.0)
	s.actor(&"bystander", &"civilian", AWAY)
	s.actor(&"north", &"puppet", NORTH_GUNMAN, { "start_slot": 3 })
	s.actor(&"south", &"puppet", SOUTH_GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	await t.frames(5)
	await _leaves_calm(t)
	await _leaves_hidden_and_the_spot_is_free(t)
	await _leaves_searching(t)
	await _leaves_running(t)
	await _leaves_walking_out(t)
	await _leaves_dead(t)
	await _others_stay(t)


## One that stands or walks, not fleeing anything.
func _leaves_calm(t: TestContext) -> void:
	var bodies := _crowd(t).civilians.size()
	var twins: int = t.world.match_handle.twins.bodies().size()
	var civ := _join(t, NORTH)
	await t.seconds(1.5)
	await _leaves(t, civ, "calm", twins)
	t.expect_eq(_crowd(t).civilians.size(), bodies, "calm: the list is as it was")


## One hidden at a spot: another then takes that very spot.
func _leaves_hidden_and_the_spot_is_free(t: TestContext) -> void:
	var twins: int = t.world.match_handle.twins.bodies().size()
	var first := _join(t, NORTH)
	var spot: Vector2 = await _hides(t, first, &"north", NORTH_GUNMAN + Vector2(300, 0))
	if spot == Vector2.INF:
		return
	t.require(not _taken(t).is_empty(), "premise: it holds its spot")
	await _leaves(t, first, "hidden", twins)
	var second := _join(t, NORTH)
	var again: Vector2 = await _hides(t, second, &"north", NORTH_GUNMAN + Vector2(300, 0))
	t.check(
		again.distance_to(spot) < APART,
		"another takes the freed spot: %s, the first's %s" % [again.round(), spot.round()],
	)
	await _leaves(t, second, "hidden again", twins)


## One whose search is still waiting for its turn (no units are served).
func _leaves_searching(t: TestContext) -> void:
	# A failed premise ends the test but not this coroutine: an override made after that is made
	# with the ledger disarmed, and stays for every later test of the process.
	if t.is_finished:
		return
	var twins: int = t.world.match_handle.twins.bodies().size()
	var units := CivilianFlightTuning.units_per_frame
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", 0)
	var civ := _join(t, NORTH)
	await t.frames(5)
	await Flight.shot(t, &"north", NORTH_GUNMAN + Vector2(300, 0))
	await t.frames(3)
	t.require(_flight(civ).state == State.SEARCHING, "premise: it is searching")
	t.require(Search._queue.size() == 1, "premise: its search waits")
	await _leaves(t, civ, "searching", twins)
	t.expect_eq(Search._queue.size(), 0, "searching: no search waits")
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", units)


## One on its way to a spot.
func _leaves_running(t: TestContext) -> void:
	var twins: int = t.world.match_handle.twins.bodies().size()
	var civ := _join(t, NORTH)
	await t.frames(5)
	await Flight.shot(t, &"north", NORTH_GUNMAN + Vector2(300, 0))
	var running := func() -> bool: return _flight(civ).state == State.RUNNING
	if not t.require(await t.until(running, 10.0), "premise: it runs"):
		return
	await _leaves(t, civ, "running", twins)


## One that hid in a tower and, the quiet over, is walking out of it.
func _leaves_walking_out(t: TestContext) -> void:
	var twins: int = t.world.match_handle.twins.bodies().size()
	var civ := _join(t, SOUTH)
	var spot: Vector2 = await _hides(t, civ, &"south", SOUTH_GUNMAN + Vector2(0, 300))
	if spot == Vector2.INF:
		return
	StaticLedger.override(CivilianFlightTuning, &"quiet_time", 1.0)
	var leaving := func() -> bool: return _flight(civ).state == State.LEAVING
	if not t.require(await t.until(leaving, 10.0), "premise: it walks out"):
		return
	await _leaves(t, civ, "walking out", twins)
	StaticLedger.override(CivilianFlightTuning, &"quiet_time", 60.0)


## One shot dead: it stays, listed, until it leaves; its blood stays.
func _leaves_dead(t: TestContext) -> void:
	if t.is_finished:
		return
	var twins: int = t.world.match_handle.twins.bodies().size()
	# It stands where it is while its search waits.
	var units := CivilianFlightTuning.units_per_frame
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", 0)
	var civ := _join(t, NORTH_GUNMAN + Vector2(-90, 0))
	await t.frames(5)
	var shooter := t.puppet(&"north")
	for i in SHOTS:
		if civ.health.is_dead:
			break
		shooter.aim_at(civ)
		await t.seconds(0.4)
		shooter.shoot()
		await t.seconds(0.2)
	if not t.require(civ.health.is_dead, "premise: it is killed"):
		return
	# Its aim is no longer held on a body that is about to go.
	shooter.aim_at(civ.global_position)
	await t.seconds(2.0)
	t.check(_crowd(t).civilians.has(civ), "dead: it stays listed")
	var blood := _blood(t)
	t.require(blood > 0, "premise: it bled")
	await _leaves(t, civ, "dead", twins)
	t.check(_blood(t) >= blood, "dead: the blood stays (%d of %d)" % [_blood(t), blood])
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", units)


## A combatant, a civilian the crowd does not list and nobody at all are not the crowd's to remove;
## one that joins in the frame another leaves is seen by the others that frame.
func _others_stay(t: TestContext) -> void:
	var crowd := _crowd(t)
	var listed := crowd.civilians.duplicate()
	var gunman := t.actor(&"north")
	var bystander := t.actor(&"bystander")
	crowd.leave(gunman)
	crowd.leave(bystander)
	crowd.leave(null)
	await t.frames(3)
	t.check(is_instance_valid(gunman) and gunman.is_inside_tree(), "the combatant stays")
	t.check(is_instance_valid(bystander) and bystander.is_inside_tree(), "the bystander stays")
	t.check(crowd.civilians == listed, "the list is as it was")

	var watcher := _join(t, NORTH)
	var goes := _join(t, NORTH + Vector2(100, 0))
	await t.frames(3)
	Crowd.near(watcher, 100.0)
	crowd.leave(goes)
	var comes := _join(t, NORTH + Vector2(60, 0))
	t.check(Crowd.near(watcher, 100.0).has(comes), "the newcomer is seen in the same frame")


## `civ` leaves, and nothing of it is left; `twins` were there before it joined. A second leave does
## nothing.
func _leaves(t: TestContext, civ: Node2D, what: String, twins: int) -> void:
	var id := civ.get_instance_id()
	var crowd := _crowd(t)
	crowd.leave(civ)
	t.check(not crowd.civilians.has(civ), "%s: off the list at once" % what)
	t.check(not _taken(t).has(id), "%s: holds no spot" % what)
	# Asked while its node is still about, its place is not taken up again.
	t.check(WorldRng.order_of(id) >= WorldRng.GONE, "%s: its spawn order is forgotten" % what)
	crowd.leave(civ)
	await t.frames(3)
	t.check(not is_instance_valid(civ), "%s: its node is freed" % what)
	crowd.leave(civ)
	t.check(WorldRng.order_of(id) >= WorldRng.GONE, "%s: still forgotten" % what)
	t.check(not _taken(t).has(id), "%s: no spot taken after" % what)
	t.expect_eq(t.world.match_handle.twins.bodies().size(), twins, "%s: its twin is gone" % what)


## A civilian joined at `at`.
func _join(t: TestContext, at: Vector2) -> Node2D:
	return _crowd(t).join(at)


## The gunman `id` fires toward `toward` and `civ` runs and hides; where (INF: it did not).
func _hides(t: TestContext, civ: Node2D, id: StringName, toward: Vector2) -> Vector2:
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, id, toward)
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return Vector2.INF
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0)
	if not t.require(seen["hidden"], "premise: it hides"):
		return Vector2.INF
	return civ.global_position


func _crowd(t: TestContext) -> MatchCivilians:
	return t.world.match_handle.crowd


## The spots the crowd's civilians hold.
func _taken(t: TestContext) -> Dictionary:
	return _crowd(t)._spots._taken


## The flight of `civ`'s controller.
func _flight(civ: Node2D) -> RefCounted:
	return civ.get_node(^"CivilianController")._flight


## The blood marks lying in the world.
func _blood(t: TestContext) -> int:
	return t.world.get_children().filter(
		func(node: Node) -> bool: return String(node.name).contains("Blood"),
	).size()
