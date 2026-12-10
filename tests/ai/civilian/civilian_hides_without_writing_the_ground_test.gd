extends GameTest
## #316, docs/civilians.md CV9: the ground a civilian is handed is only read. One that flees, picks
## a hiding place and takes it leaves its ground as it was.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const GUNMAN := Vector2(120, 420)
const SPOT := Vector2(800, 420)


func describe() -> Dictionary:
	return {
		"name": "A civilian that takes a hiding place leaves its ground unchanged",
		"description": "A civilian hears a shot and hides behind a wardrobe: the ground it was "
			+ "handed holds what it held before.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 840))
	s.object(&"cover", "wardrobe", Vector2(730, 420), { "rotated": true })
	s.actor(&"civ", &"civilian", Vector2(500, 420))
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var ground := Flight.hand_ground(civ, [Flight.spot_room(SPOT)])
	var before := _held(ground)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var there := func() -> bool:
		return Flight.hidden(civ) and civ.global_position.distance_to(SPOT) < 30.0
	if not t.require(await t.until(there, 8.0), "premise: it takes the spot and hides there"):
		return
	var after := _held(ground)
	var changed := before.keys().filter(
		func(field: String) -> bool: return after[field] != before[field],
	)
	t.check(changed.is_empty(), "the ground is as it was handed (changed: %s)" % [changed])


## A copy of every field `ground` holds, by name.
func _held(ground: CivilianGround) -> Dictionary:
	var out := {}
	for property: Dictionary in ground.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = ground.get(property["name"])
			out[property["name"]] = value.duplicate(true) if value is Array else value
	return out
