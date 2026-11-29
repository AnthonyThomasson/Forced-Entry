extends GameTest
## #270: a lone house has no civilians unless the match spec asks for some. Asked, they stand on
## the ground outside it, a generated house's sidewalk, out of every room and out of the front
## door's strip. A hand-built house with no ground outside it (an arena) gets none, and the match
## is built all the same.

const District := preload("res://tests/_worldgen/district_probe.gd")
const MainProbe := preload("res://tests/_main/main_probe.gd")
const ArenaBuilder := preload("res://scenes/testing/arena_builder.gd")
const SEED := 7
const PLAN := "garage_home"
const ASKED := 12


func describe() -> Dictionary:
	return {
		"name": "A lone house has the civilians its match asks for, on its sidewalk",
		"description": "A match in a generated lone house that names a civilian count stands "
			+ "them on the sidewalk round it; one in an arena, with no ground outside, none.",
		"tags": ["setup", "match", "civilian", "spawn"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))


func run(t: TestContext) -> void:
	var yard := MainProbe.viewport(t)
	var house := WorldGen.generate(SEED, PLAN, Vector2(600, 800), yard)
	var lone := await _built(house)
	if t.require(not lone.is_empty() and not lone.has("district"), "premise: a lone house"):
		_check_stood(t, lone)
	var field := MainProbe.viewport(t)
	var arena := ArenaBuilder.build({ "rect": Rect2(0, 0, 600, 400) }, field)
	var bare := await _built(arena)
	if t.require(not bare.is_empty(), "the arena match is built"):
		t.expect_eq((bare["civilians"] as Array).size(), 0, "no ground outside: no civilians")


## The handle of a match in `house` asking for `ASKED` civilians, in a world of its own.
func _built(house: Node2D) -> Dictionary:
	var world := Node2D.new()
	house.get_parent().add_child(world)
	return await MatchBuilder.build(
		MatchBuilder.spec({ "seed": SEED, "house": house, "civilians": ASKED }), world
	)


## The asked-for civilians stand on the sidewalk, out of the rooms and the front door's strip.
func _check_stood(t: TestContext, handle: Dictionary) -> void:
	var civilians: Array = handle["civilians"]
	t.expect_eq(civilians.size(), ASKED, "the lone house has the civilians asked for")
	var streets := WorldGen.get_street(handle["house"])
	var front: Dictionary = handle["openings"].filter(
		func(o: Dictionary) -> bool: return o["front"],
	)[0]
	var along := (front["outward"][0] as Vector2).orthogonal()
	for civilian: Node2D in civilians:
		var at := civilian.global_position
		t.check(District.covered(streets, at, "sidewalk"), "%s: on the sidewalk" % civilian.name)
		for room: Dictionary in handle["rooms"]:
			t.check(
				not (room["rect"] as Rect2).grow(6.0).has_point(at),
				"%s: not in the %s or its wall" % [civilian.name, room["key"]],
			)
		t.check(
			absf((at - front["pos"]).dot(along)) > float(front["width"]) / 2.0,
			"%s: out of the front door's strip" % civilian.name,
		)
