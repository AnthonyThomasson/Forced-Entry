extends GameTest
## The 3D bodies the twin space hands out are General's three bases (interface 29): a free piece
## and a vehicle are led by a `LedBody` (`TwinSpace.leader_of`), a character walks as a
## `WalkerBody` (`walker_of`), a standing house door is turned by a `DrivenBody`, and a wall's
## twin is none of them. A reader of one gets the others as null.


func describe() -> Dictionary:
	return {
		"name": "The twin space's 3D bodies are typed",
		"description": "A free piece and a car are led by a LedBody, a character walks as a "
			+ "WalkerBody, a house door's leaf is a DrivenBody; leader_of and walker_of name "
			+ "only their own kind.",
		"tags": ["twins", "3d", "leader"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.layout([
		{ "key": "west", "type": "living_room", "rect": Rect2(0, 0, 800, 800) },
		{ "key": "east", "type": "bedroom", "rect": Rect2(800, 0, 400, 800) },
	], [{
		"pos": Vector2(800, 400), "width": 52.0,
		"door": {
			"name": "door", "material": "hollow", "style": "flush",
			"hinge": Vector2(800, 374), "swing_into": Vector2.RIGHT,
		},
	}])
	s.object(&"chair", &"chair", Vector2(150, 150))
	s.vehicle(&"car", &"car", Vector2(450, 600))
	s.actor(&"walker", &"puppet", Vector2(100, 400))


func run(t: TestContext) -> void:
	await t.frames(3)
	var chair := t.object(&"chair")
	var car: Node2D = t.vehicle(&"car")
	var walker := t.actor(&"walker")
	var door: Node2D = t.object(&"door")
	for led: Node2D in [chair, car]:
		t.check(TwinSpace.leader_of(led) is LedBody, "%s is led by a LedBody" % led.name)
		t.check(TwinSpace.walker_of(led) == null, "%s has no walker" % led.name)
	t.check(TwinSpace.walker_of(walker) is WalkerBody, "the character walks as a WalkerBody")
	t.check(TwinSpace.leader_of(walker) == null, "the character has no led body")
	t.check(TwinSpace.twin_for(door) is DrivenBody, "the door's twin is a DrivenBody")
	t.check(TwinSpace.leader_of(door) == null, "a standing door has no led body")
	t.check(TwinSpace.walker_of(door) == null, "a standing door has no walker")
