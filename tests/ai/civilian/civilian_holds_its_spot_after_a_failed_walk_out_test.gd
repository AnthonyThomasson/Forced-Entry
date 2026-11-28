extends GameTest
## #270, docs/civilians.md CV12: a civilian whose walk out gets no further hides again where it is,
## and holds that spot, so no other is sent there.

const Indoors := preload("res://tests/_ai/civilian_indoors_probe.gd")
const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Spots := preload("res://scenes/ai/civilian/civilian_hide_spots.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian whose walk out fails hides again and holds its spot",
		"description": "Held where it is as it walks out of a tower, a civilian crouches again "
			+ "and takes that spot; let go, it gets out.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Indoors.configure(s)
	s.actor(&"civ", &"civilian", Indoors.BY_DOOR)


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(2)
	civ.global_position = Indoors.BY_DOOR
	Indoors.shot_by(civ)
	var crouched := func() -> bool: return Flight.hidden(civ)
	if not t.require(await t.until(crouched, 3.0), "premise: it hides"):
		return
	var at := civ.global_position
	var stands := func() -> bool: return civ.movement.posture() == &"stand"
	if not t.require(await t.until(stands, Indoors.QUIET + 3.0), "premise: it sets off out"):
		return
	var down := func() -> bool: return civ.movement.posture() == &"crouch"
	if not t.require(await Indoors.pin(t, civ, at, down, 15.0), "it crouches again"):
		return
	var brain: Object = TestContext.controller_of(civ, &"walk_on")
	var ground: Dictionary = brain.get("_flight").get("_ground")
	# What a search asks of a spot before it sends a civilian there.
	t.check(Spots.taken_by_another(ground, 0, at), "its spot is taken")
	var tower := Flight.tower(t, Indoors.BLOCK)
	var left := func() -> bool: return not tower.has_point(civ.global_position)
	t.check(await t.until(left, 20.0), "let go, it gets out (at %s)" % civ.global_position.round())
	var calm := func() -> bool: return not Spots.taken_by_another(ground, 0, at)
	t.check(await t.until(calm, 5.0), "and lets the spot go")
