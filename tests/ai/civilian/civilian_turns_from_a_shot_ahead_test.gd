extends GameTest
## #270, docs/civilians.md CV11: a civilian running from shooting that is then shot at from
## another side, by one who can see it, starts a flight from there. A second shot early in the
## flight, before it may be turned, is not lost: it turns once it may, and ends out of that sight.
## Re-pinned for #343: the road west of the house's block is 340 px, not 200, so START and SECOND,
## on the block past it, lie 140 px further west, and at y 30, was 40: on the old line the run west
## bumps a loose street bin, which the civilian then picks as cover and shoves aside coming back.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(-813, 30)
## East of the civilian, and well ahead of its way west.
const FIRST := Vector2(-360, -12)
const SECOND := Vector2(-1300, 30)
## The second fires once the civilian is running (px west of its start).
const GONE := 40.0
## A flight is not turned before it has had this long (s, the default).
const SETTLE := 1.5


func describe() -> Dictionary:
	return {
		"name": "A civilian turns from a shot ahead of it",
		"description": "Running west from one gunman, a civilian is soon shot at from the west: it "
			+ "turns and hides from the second.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# The places above are of the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.curbs", false)
	# Nor checkpoints: the flight hinges on how the civilian jams on a wall. Two or more plain
	# static bodies anywhere in the district, thousands of px off and with no checkpoint code, tip
	# it the other way with the same failure; one alone did not.
	s.switch(&"worldgen.checkpoints", false)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"first", &"puppet", FIRST, { "start_slot": 3 })
	s.actor(&"second", &"puppet", SECOND, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(300, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var began := t.time
	var off := func() -> bool: return civ.global_position.x < START.x - GONE
	if not t.require(await t.until(off, 5.0), "premise: it runs west (%s)" % civ.position):
		return
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(-300, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	t.require(t.time - began < SETTLE, "premise: early in the flight")
	t.require(Flight.seen_from(civ, second), "premise: the second gunman sees the civilian")
	var then := civ.global_position.distance_to(second)
	# Time for it to be turned, to look and to get well away: stopped only where it first made
	# for, it would be no further off than at the shot.
	await t.seconds(3.0)
	var now := civ.global_position.distance_to(second)
	t.check(now >= then + 80.0, "it has turned and got away: %.0f px from %.0f" % [now, then])
	var down := func() -> bool: return Flight.hidden(civ)
	t.check(await t.until(down, 15.0), "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(
		not Flight.seen_from(civ, second),
		"out of the second gunman's sight: %s" % civ.position,
	)
