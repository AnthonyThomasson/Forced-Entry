extends RefCounted
## Probe helper (not a test): walk a snapshot with the planner, as the decision tests do.

const DecisionPlanner := preload("res://scenes/ai/decision/decision_planner.gd")


## `snap` walked on a fresh planner set up from the NPC's own tuning and perception (so its rules
## are the NPC's as they stand now) and scripted Von:
## `{ leaf, levels }` (the levels without their timings), or `{}` when it did not end.
static func walk(t: TestContext, brain: Node, snap: Snapshot) -> Dictionary:
	var planner: Node = DecisionPlanner.new()
	t.world.add_child(planner)
	planner.setup(brain.tuning.decision, brain.get("_perception"))
	var leaf := {}
	planner.decided.connect(func(l: Dictionary) -> void: leaf.merge(l))
	planner.begin(snap, false)
	for i in 40:
		if not planner.is_pending():
			break
		await t.frames(1)
	var levels: Array = planner.debug_state()["levels"].duplicate(true)
	for level in levels:
		level.erase("ms")
	planner.queue_free()
	return {} if leaf.is_empty() else { "leaf": leaf, "levels": levels }
