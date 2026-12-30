extends GameTest
## #270, docs/civilians.md CV12: a hidden civilian with no way out stays crouched until it leaves.
## Re-pinned for #343: block 8 lies 140 px further east and south (340 px roads), and `out` with it.

const Indoors := preload("res://tests/_ai/civilian_indoors_probe.gd")
const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian with no way out stays crouched",
		"description": "Hidden in a pocket the map seals, with no way it went in, a civilian "
			+ "stays crouched after the quiet spell.",
		"tags": ["ai", "civilian", "district", "flight", "door", "navigation"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Indoors.configure(s)
	s.actor(&"civ", &"civilian", Indoors.SEALED)


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	# Held where it is until the map has taken the open door in.
	civ.set_physics_process(false)
	var door := Flight.door_at(t, Indoors.DOOR)
	if not t.require(door != null, "premise: the tower's door"):
		return
	door.open_fully(null)
	var map := NavWorld.map_of(civ)
	var out := Vector2(1780, 950)
	var sealed := func() -> bool:
		var way := NavBuilder.route(map, Indoors.SEALED, out)
		return way[way.size() - 1].distance_to(out) > 40.0
	if not t.require(await t.until(sealed, 8.0), "premise: the open leaf seals the pocket"):
		return
	civ.set_physics_process(true)
	Indoors.shot_by(civ)
	var crouched := func() -> bool: return Flight.hidden(civ)
	if not t.require(await t.until(crouched, 3.0), "premise: it hides"):
		return
	var stood := [false]
	await t.until(
		func() -> bool:
			stood[0] = stood[0] or civ.posture.stance() != &"crouch"
			return false,
		Indoors.QUIET + 6.0,
	)
	t.check(not stood[0], "it stays crouched past the quiet spell")
	t.check(Flight.tower(t, Indoors.BLOCK).has_point(civ.global_position), "premise: still in")
