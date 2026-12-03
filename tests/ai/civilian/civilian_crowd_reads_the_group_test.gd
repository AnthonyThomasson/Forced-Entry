extends GameTest
## #296, the civilians' look for who is about them (`civilian_crowd.gd`): it reads only a few, so
## it is held to what a pass over the whole group `characters` finds, in the group's order, and,
## since the sort of the frame, with a body moved less than 24 px, one spawned, and one freed as
## another is added.

const Crowd := preload("res://scenes/ai/civilian/civilian_crowd.gd")
const CIVILIANS := 40
## They stand about this square (px) side.
const SQUARE := 400.0
## The reaches asked: a dash's and a walk's.
const REACHES: Array[float] = [28.0, 65.0]
const SEED := 296


func describe() -> Dictionary:
	return {
		"name": "A civilian's look finds the characters a pass over them all finds",
		"description": "Forty civilians stood about a square: each one's look about it holds "
			+ "every character within reach, in the group's order, with one moved, spawned or "
			+ "freed since the frame's sort.",
		"tags": ["ai", "civilian", "steering"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-200, -200, 1400, 800))
	s.von_down()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for i in CIVILIANS:
		s.actor(
			_name(i), &"civilian",
			Vector2(rng.randf() * SQUARE, rng.randf() * SQUARE),
		)
	s.actor(&"far", &"civilian", Vector2(1000, 200))


func run(t: TestContext) -> void:
	await t.frames(5)
	var civilians: Array = []
	for i in CIVILIANS:
		civilians.append(t.actor(_name(i)))
	var found := 0
	for reach in REACHES:
		for civ: Node2D in civilians:
			var plain := _within(civ.get_tree().get_nodes_in_group(&"characters"), civ, reach)
			found += plain.size() - 1
			if not t.require(
					_within(Crowd.near(civ, reach), civ, reach) == plain,
					"%s's look at %.0f px finds what a pass finds" % [civ.name, reach],
			):
				return
	t.require(found > CIVILIANS, "premise: they stand about each other (%d found)" % found)
	var asker: Node2D = civilians[0]
	var far := t.actor(&"far")
	# Just out of a walk's reach at this frame's sort, then 20 px closer, in the same frame.
	far.global_position = asker.global_position + Vector2(REACHES[1] + 18.0, 0.0)
	await t.frames(1)
	far.global_position = asker.global_position + Vector2(REACHES[1] + 18.0, 0.0)
	Crowd.near(asker, REACHES[1])
	far.global_position = asker.global_position + Vector2(REACHES[1] - 2.0, 0.0)
	t.check(far in Crowd.near(asker, REACHES[1]), "one moved into reach since the sort is found")
	var spawned := _stand_beside(asker)
	t.check(spawned in Crowd.near(asker, REACHES[0]), "one spawned since the sort is found")
	spawned.free()
	var gone: Node2D = civilians[1]
	gone.global_position = asker.global_position + Vector2(10.0, 0.0)
	await t.frames(1)
	gone.global_position = asker.global_position + Vector2(10.0, 0.0)
	t.require(gone in Crowd.near(asker, REACHES[0]), "premise: the one beside it is found")
	var count := asker.get_tree().get_node_count_in_group(&"characters")
	gone.free()
	# One added as one goes: the group's size is what it was, so the frame's sort stands.
	var added := _stand_beside(asker)
	t.require(
		asker.get_tree().get_node_count_in_group(&"characters") == count,
		"premise: as many characters as before",
	)
	var after := Crowd.near(asker, REACHES[0])
	t.check(
		after.all(func(other: Variant) -> bool: return is_instance_valid(other)),
		"one freed since the sort is not answered",
	)
	added.free()


## A bare member of the group `characters` 5 px off `of`, beside it in the world.
static func _stand_beside(of: Node2D) -> Node2D:
	var body := Node2D.new()
	of.get_parent().add_child(body)
	body.global_position = of.global_position + Vector2(0.0, 5.0)
	body.add_to_group(&"characters")
	return body


## Of `bodies`, those within `reach` px of `of` along both axes, in their order.
static func _within(bodies: Array, of: Node2D, reach: float) -> Array:
	return bodies.filter(
		func(other: Node2D) -> bool:
			var rel := other.global_position - of.global_position
			return absf(rel.x) <= reach and absf(rel.y) <= reach,
	)


static func _name(i: int) -> StringName:
	return StringName("civ%d" % i)
