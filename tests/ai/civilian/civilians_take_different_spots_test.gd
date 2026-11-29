extends GameTest
## #270, docs/civilians.md CV9: a civilian takes no spot another has taken. Two hear one shot with
## one near hiding place and one further: one goes to each.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const GUNMAN := Vector2(120, 420)
const NEAR := Vector2(800, 420)
const FAR := Vector2(800, 170)


func describe() -> Dictionary:
	return {
		"name": "Two civilians do not hide in one spot",
		"description": "Of two who hear one shot, one takes the near spot and the other the far.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 840))
	s.object(&"cover", "wardrobe", Vector2(730, 420), { "rotated": true })
	s.object(&"cover_far", "wardrobe", Vector2(730, 196), { "rotated": true })
	s.actor(&"one", &"civilian", Vector2(500, 390))
	s.actor(&"two", &"civilian", Vector2(500, 450))
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var one := t.actor(&"one") as Node2D
	var two := t.actor(&"two") as Node2D
	await t.frames(5)
	var rooms := [Flight.spot_room(NEAR), Flight.spot_room(FAR)]
	Flight.hand_one_ground([one, two], rooms)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	await t.seconds(6.0)
	t.require(Flight.hidden(one) and Flight.hidden(two), "premise: both have stopped")
	var at := [one.global_position, two.global_position]
	var near := at.filter(func(p: Vector2) -> bool: return p.distance_to(NEAR) < 30.0).size()
	var far := at.filter(func(p: Vector2) -> bool: return p.distance_to(FAR) < 30.0).size()
	t.check(near == 1 and far == 1, "one at each: %s" % [at])
