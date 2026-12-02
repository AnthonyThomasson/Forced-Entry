extends GameTest
## The decision's throw-spot search (among `Snapshot.prepare`'s steps, run by the decision job) is
## skipped when the NPC carries no grenade: it can make no throw, so `grenade_ready` is false
## without the scan of candidates, the rank and the routes (17 to 31 units a decision in a 10v10
## cost most of their share there). With a frag in the pack the same situation does search.

const Kind := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd").Kind
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const NPC := Vector2(150, 250)


func describe() -> Dictionary:
	return {
		"name": "A decision with no grenade in the pack makes no throw search",
		"description": "An NPC that knows a hostile and carries no grenade has the fact "
			+ "grenade_ready false and no throw search to run; with a frag it gets one.",
		"tags": ["ai", "decision", "grenade", "scripted"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 400))
	s.von_script([])
	s.switch(&"ai.callouts", false)
	s.actor(&"d", &"defender", NPC, { "movement:speed": 0.0, "facing": Vector2.RIGHT })
	s.actor(
		&"h", &"puppet", Vector2(600, 250), { "faction": &"invader", "health:maximum": 1_000_000.0 }
	)


func run(t: TestContext) -> void:
	var brain := t.controller(&"d", &"debug_state")
	var seen := func() -> bool: return (
		(brain.debug_state().get("contacts", []) as Array).any(func(c): return c.get("hostile"))
	)
	if not t.require(await t.until(seen, 3.0), "set-up: the defender sees the hostile"):
		return
	var perception: Node = brain.get("_perception")
	var goal: String = brain.get("goal")
	var bare := _snapshot(perception, goal)
	var counted := _searches()
	var steps: RefCounted = bare.prepare(false)
	t.check(not bare.facts().has("grenade_ready"), "nothing is answered before a step is asked")
	t.expect_eq(steps.next_kind(), Kind.DONE, "no grenade carried: no step to run")
	t.expect_eq(bare.facts().get("grenade_ready"), false, "... and grenade_ready is false")
	t.expect_eq(_searches(), counted, "no grenade carried: no throw search")
	Probe.arm(t.actor(&"d"), 0, 1)
	var armed := _snapshot(perception, goal)
	armed.prepare(false).next_kind()
	t.expect_eq(_searches(), counted + 1, "with a frag in the pack: a throw search")


## How many throw searches have been begun (`SnapshotCounts`).
func _searches() -> int:
	return int(SnapshotCounts.built.get("grenade_ready", 0))


## A snapshot built whole from what the NPC knows now.
func _snapshot(perception: Node, goal: String) -> Snapshot:
	return perception.sense(goal, "", 0)
