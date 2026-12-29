extends GameTest
## Desired (ticket #41): the composition root gives the human the stack radio.
## `Squads.build` (the one build of a match's squads, which `MatchBuilder.squads_over` calls)
## attaches a `PlayerStack` to the human, handed the house's rooms and doorways, and returns it for
## the markers to watch.


func describe() -> Dictionary:
	return {
		"name": "Main gives the human the stack radio",
		"description": "Squads.build attaches a PlayerStack child to the human, with the house's "
			+ "doorways, and returns it.",
		"tags": ["setup", "match", "stack"],
		"timeout": 8.0,
	}


func configure(s: TestSetup) -> void:
	s.house(18)
	s.actor(&"me", &"puppet", Vector2(400, 700), { "faction": &"invader" })


func run(t: TestContext) -> void:
	var me := t.actor(&"me")
	var site := SiteInfo.new()
	site.rooms = t.rooms
	site.openings = t.world.get("openings")
	var human := SquadHuman.new()
	human.character = me
	var stack: Node = Squads.build(t.world, [me], site, human).player_stack
	if not t.require(stack != null, "Squads.build returns the human's stack"):
		return
	t.check(stack.get_parent() == me, "the stack is a child of the player")
	t.check(stack.has_method("view"), "which the markers can read (view)")
	t.check(
		(stack.view() as Dictionary).is_empty(),
		"and which has no reservation with no team in sight",
	)
