extends GameTest
## #345, docs/civilians.md CV18: a civilian joins and leaves between two ticks of the player's
## view. The view queues every body that enters the tree and reads it on its next tick, when this
## one is freed: nothing comes of it, and no error (a logged one fails the test).

const Vision := preload("res://tests/_vision/vision_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian gone before the view looks is no error",
		"description": "With the player's view on, a civilian joins and leaves in one idle call.",
		"tags": ["vision", "civilian"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 400))
	s.switch(&"vision.enabled", true)
	s.actor(&"viewer", &"puppet", Vector2(200, 200), { "facing": Vector2.RIGHT })
	s.view(&"viewer")


func run(t: TestContext) -> void:
	var crowd: MatchCivilians = t.world.match_handle.crowd
	await t.seconds(0.5)
	var view := t.world.get_tree().get_first_node_in_group(Vision.GROUP)
	if not t.require(view != null, "premise: the view watches"):
		return
	var come_and_go := func() -> void: crowd.leave(crowd.join(Vector2(500, 200)))
	come_and_go.call_deferred()
	await t.seconds(0.5)
	t.check(crowd.civilians.is_empty(), "it has left")
