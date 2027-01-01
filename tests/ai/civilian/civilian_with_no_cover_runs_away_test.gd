extends GameTest
## #270, docs/civilians.md CV9: with no spot whose way keeps off the shooter, a civilian runs
## straight away from where the shot came from, never toward it, and crouches there.
## Re-pinned for #343: the road west of the house's block is 340 px, not 200, so START, on the
## sidewalk past it, lies 140 px further west.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(-813, 40)
const GUNMAN := Vector2(-360, -12)


func describe() -> Dictionary:
	return {
		"name": "A civilian with nowhere to hide runs straight away",
		"description": "Shot at from the east with no cover it can get to without coming nearer, "
			+ "a civilian runs straight away and crouches.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var start := civ.global_position.distance_to(source)
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0, Flight.house(t))
	t.check(seen["ran"], "it runs")
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(
		seen["least"] >= start - 6.0,
		"it never comes nearer the shot: %.0f px from %.0f" % [seen["least"], start],
	)
	var now := civ.global_position.distance_to(source)
	t.check(now >= start + 150.0, "it got well away: %.0f px from %.0f" % [now, start])
