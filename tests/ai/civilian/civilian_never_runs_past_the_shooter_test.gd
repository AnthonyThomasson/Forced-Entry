extends GameTest
## #270, docs/civilians.md CV9: cover that lies past the shooter is not taken. A civilian is shot
## at from the south along its sidewalk, with good cover beyond the gunman: it hides without ever
## coming nearer where the shot came from.
## Re-pinned for #343: the road east of the house is 340 px, not 200, so the block with the cover
## lies 140 px further east (and 40 north), and both places move east with it (unmoved, that cover
## is 672 px off, past
## `search_radius`, and with no spot a civilian runs straight and crouches seen or not: CV9).

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(880, -1138)
const GUNMAN := Vector2(826, -820)


func describe() -> Dictionary:
	return {
		"name": "A civilian never runs past the shooter to cover",
		"description": "Shot at from the south, with cover beyond the gunman, a civilian hides "
			+ "elsewhere, never nearer the shot than it started.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# START and GUNMAN are places in the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(0, 300))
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
	t.check(not Flight.seen_from(civ, source), "the gunman's place cannot see it")
