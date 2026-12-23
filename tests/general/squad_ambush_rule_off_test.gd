extends GameTest
## The defenders' ambush rule (#128, interface 21) runs for the defenders' squad alone, and never
## while the human leads it: a human-led defender squad and the invaders' AI-led squad, each hearing
## a threat its side's radio places outside its leader's room by a doorway, order no ambush.
##
## Mechanism test (scripted): the radio calls are the test's own, posted by an NPC member of each
## side. Squads declared as a match builds them (`s.squads`, `MatchBuilder.build_squads`), the
## defenders' led by a household puppet standing in for the human (`human`). Over the bare Terrace
## house: the defenders in the living room's west end, the invaders in the kitchen's east end, the
## wall between them hiding each side from the other. Premise switches: every NPC's
## `movement:speed` is 0, so each leader's room stays the one it starts in while the rule is read,
## and Von is scripted (a crew left alone walks its leader out of its room).

const Maps := preload("res://tests/_ai/flank_maps.gd")
const AmbushRule := preload("res://tests/_ai/ambush_rule_probe.gd")
## Outside by the front door: the defenders' attack comes into the living room by the hall's
## doorway.
const OUTSIDE_FRONT := Vector2(-100, 415)
## The hall's west end: the invaders' attack comes into the kitchen by a doorway too.
const IN_HALL := Vector2(300, 415)


func describe() -> Dictionary:
	return {
		"name": "The ambush rule is off for a human-led squad and for the invaders",
		"description": "A defender squad the human leads and the invaders' AI-led squad, each "
			+ "hearing a threat outside its leader's room, order no ambush (#128).",
		"tags": ["ai", "leadership", "squad", "order", "ambush", "human"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s, false)
	var still := { "movement:speed": 0.0 }  # premise: each leader's room stays its own
	s.actor(&"me", &"puppet", Vector2(200, 40), { "faction": &"household" })
	s.actor(&"d1", &"defender", Vector2(60, 40), still)
	s.actor(&"d2", &"defender", Vector2(120, 60), still)
	s.actor(&"d3", &"defender", Vector2(60, 100), still)
	s.actor(&"i1", &"invader", Vector2(800, 40), still)
	s.actor(&"i2", &"invader", Vector2(800, 90), still)
	s.actor(&"i3", &"invader", Vector2(760, 60), still)
	s.von_script([{ "pick": "wait" }])
	s.squads({ "human": &"me" })


func run(t: TestContext) -> void:
	var defenders: Node = t.world.squad(&"household")
	var invaders: Node = t.world.squad(&"invader")
	if not t.require(
			defenders != null and defenders.leader() == t.actor(&"me"),
			"premise: the defenders' squad, led by the human",
	):
		return
	if not t.require(
			invaders != null and invaders.leader() == t.actor(&"i1"),
			"premise: the invaders' squad, led by i1 (an AI)",
	):
		return
	await t.seconds(0.5)
	t.check(
		await AmbushRule.combat_call(t, t.actor(&"d2"), &"household", OUTSIDE_FRONT) == null,
		"the human-led defenders order no ambush on a threat outside the front door",
	)
	t.check(
		await AmbushRule.combat_call(t, t.actor(&"i2"), &"invader", IN_HALL) == null,
		"the invaders order no ambush on a threat in the hall",
	)
	t.check(
		await AmbushRule.combat_call(
			t,
			t.actor(&"i1"),
			&"invader",
			IN_HALL + Vector2(40, 0),
		) == null,
		"nor on their leader's own call",
	)
