extends GameTest
## A level of the walk that reads a hostile's throws not built yet does not build them: it stalls
## (`DecisionPlanner.stalled`, a `{ name, id }`), the decision job builds that group a priced step
## at a time and the level runs again. A read that built the group whole was one frame of 120 ms in
## a grenade match (`perf/grenade_match_stress`), and a step of the walk asks the arc planner
## nothing.
##
## The Terrace house of `ai/decision/throw_groups_built_before_the_walk`: an invader with a frag and
## a stun outside the back door and two householders in the kitchen it sees through the doorway;
## the throw search has run, the grenade piece has not: the groups the walk reads are not built. A
## stalled walk abandoned leaves nothing on its snapshot that holds up a later walk of it.

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const PrepareSteps := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")
const I_AT := Vector2(960, 190)
const H_JAMB := Vector2(660, 120)
const H_OTHER := Vector2(700, 160)
## Levels the test walks at most, and the stalls they may make: a group a time.
const MOST_STEPS := 12
const MOST_STALLS := 6


func describe() -> Dictionary:
	return {
		"name": "A walk read of an unbuilt group stalls and never builds it whole",
		"description": "A level that reads a hostile's throws not built yet stalls with the "
			+ "group it needs; built by its steps the level runs again, and no step of the walk "
			+ "asks the arc planner. A stalled walk abandoned, its snapshot walked again undriven, "
			+ "is not held up.",
		"tags": ["ai", "decision", "grenade", "snapshot", "perf"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s, false)
	s.von_script([])
	s.switch(&"ai.callouts", false)
	s.switch(&"ai.hostile_on_trespass", false)
	s.actor(&"i", &"invader", I_AT, { "movement:speed": 0.0, "facing": Vector2.LEFT })
	GrenadeAi.hostile(s, &"h", H_JAMB, Maps.DOOR_BACK)
	GrenadeAi.hostile(s, &"h2", H_OTHER, Maps.DOOR_BACK)
	s.set_props(
		&"i",
		"GoalController",
		{
			"tuning:decision:decide_interval": 1000.0,
			"tuning:decision:tactic_interval": 1000.0,
			"tuning:decision:max_commit_time": 1000.0,
		},
	)


func run(t: TestContext) -> void:
	var inv := t.actor(&"i")
	Probe.arm(inv, 1, 1)
	await t.frames(3)
	var brain := t.controller(&"i", &"debug_state")
	var perception: Node = brain.get("_perception")
	var planner: Object = (brain.get("_job") as RefCounted).planner
	inv.facing = (H_JAMB - I_AT).normalized()
	var seen := await t.until(
		func() -> bool:
			return (brain.debug_state().get("contacts", []) as Array).filter(
				func(c): return c.get("hostile", false)
			).size() >= 2,
		3.0,
	)
	if not t.require(seen, "set-up: the invader sees both householders"):
		return
	var snap := _prepared(perception, brain)
	if not t.require(snap.facts().get("grenade_ready", false), "set-up: the search finds a throw"):
		return
	planner.begin(snap, false)
	var stalls := await _walk(t, planner, snap)
	planner.cancel()
	t.check(stalls >= 1, "premise: the walk reads a group not built (%d stalls)" % stalls)
	t.check(stalls <= MOST_STALLS, "a group a stall, never more than the hostiles' (%d)" % stalls)
	await _walked_again_undriven(t, planner, _prepared(perception, brain))


## A snapshot with the groups the job builds ahead of the walk built, and the grenade piece left
## out: the root's exposure reads the throws at the nearest hostile.
func _prepared(perception: Node, brain: Node) -> Snapshot:
	var snap: Snapshot = perception.sense(brain.get("goal"), "", 0)
	_search(snap)
	return snap


## A walk of `snap` that stalls and is abandoned, then `snap` walked undriven, which builds what it
## reads: nothing the abandoned walk stalled on holds it up.
func _walked_again_undriven(t: TestContext, planner: Object, snap: Snapshot) -> void:
	planner.begin(snap, false)
	var stalled := false
	var frames := 0
	while planner.is_pending() and not stalled and frames < 600:
		frames += 1
		if not planner.has_piece():
			await t.frames(1)
			continue
		planner.step()
		stalled = not planner.stalled().is_empty()
	planner.cancel()
	if not t.require(stalled, "premise: the walk to abandon stalled"):
		return
	planner.driven = false
	planner.begin(snap, false)  # Undriven: its first level runs inside this call.
	t.check(
		not planner.debug_state()["levels"].is_empty(),
		"the abandoned walk's snapshot, walked again undriven, runs its first level at once",
	)
	planner.cancel()
	planner.driven = true


## Step the walk's levels (Von answers between them), building each group a level stalls on; how
## many levels stalled.
func _walk(t: TestContext, planner: Object, snap: Snapshot) -> int:
	var stalls := 0
	var steps := 0
	while planner.is_pending() and steps < MOST_STEPS:
		if not planner.has_piece():
			await t.frames(1)  # Von is being asked: its answer makes the next level ready
			continue
		steps += 1
		var plans := GrenadeArc.plans
		planner.step()
		t.expect_eq(GrenadeArc.plans, plans, "a step of the walk asks the arc planner nothing")
		var need: Dictionary = planner.stalled()
		if need.is_empty():
			continue
		stalls += 1
		t.check(
			not _holds(snap, need),
			"it stalls on a group not built (%s of %d)" % [need["name"], need["id"]],
		)
		_run_steps(snap.steps_for(need))
		t.check(_holds(snap, need), "its steps build the group it needs")
	return stalls


## Whether `snap` holds the group `need` (`{ name, id }`) names.
func _holds(snap: Snapshot, need: Dictionary) -> bool:
	var of: Dictionary = (
		snap.options()
		if need["id"] == Snapshot.GLOBAL
		else snap.options()["per_target"][need["id"]]
	)
	return of.has(need["name"])


## The root's groups and the throw search, the throws it found left unbuilt: `prepare`'s steps,
## stopped once the search has answered. A search that ends in a step stops them before the grenade
## group is begun; one that `next_kind()` ends with free work may begin it, and it is not stored
## until its own steps run.
func _search(snap: Snapshot) -> void:
	var steps: RefCounted = snap.prepare(true)
	var guard := 0
	while guard < 500 and not snap.facts().has("grenade_ready"):
		var kind: int = steps.next_kind()
		if kind == PrepareSteps.Kind.DONE or snap.facts().has("grenade_ready"):
			return
		steps.step()
		guard += 1


## Run every step of `steps` (a stall's; null: none to run).
func _run_steps(steps: RefCounted) -> void:
	var guard := 0
	while steps != null and guard < 500:
		if steps.next_kind() == PrepareSteps.Kind.DONE:
			return
		steps.step()
		guard += 1
