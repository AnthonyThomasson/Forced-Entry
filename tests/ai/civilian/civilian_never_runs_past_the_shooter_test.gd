extends GameTest
## #270, docs/civilians.md CV9: cover that lies past the shooter is not taken. A civilian is shot
## at from the south along its sidewalk, with good cover beyond the gunman: it hides without ever
## coming nearer where the shot came from.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(740, -1138)
const GUNMAN := Vector2(686, -820)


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
	s.switch(&"worldgen.curbs", false)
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
