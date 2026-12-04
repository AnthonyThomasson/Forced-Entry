extends GameTest
## The throws a decision found are built ahead of the walk, what it would otherwise build in one
## frame (`Snapshot.prepare`'s steps; G17 with the work-unit budget of `decision-prices.md`): once
## the throw search has found a throw, the throws at the hostile it found it at are built a unit a
## step; the sources it went through before that are the empty group, with no planner call and equal
## to the group built whole, and the others are built when the walk reads them: it stalls on one
## and the job builds it (`ai/decision/walk_stalls_on_an_unbuilt_group`). Once it has found
## none, every grenade group is the empty one the same way (the search and the groups agree,
## `ai/decision/throw_piece_matches_whole`).
##
## The Terrace house of `ai/decision/throw_piece_matches_whole`: an invader with a frag and a stun
## outside the back door and two householders in the kitchen it sees through the doorway.

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const Kind := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd").Kind
const I_AT := Vector2(960, 190)
const H_JAMB := Vector2(660, 120)
const H_OTHER := Vector2(700, 160)
const FAR := Vector2(1500, 190)


func describe() -> Dictionary:
	return {
		"name": "The throws found are built before the walk, the sources passed are none",
		"description": "With a throw found, the grenade piece builds the throws at the hostile "
			+ "it was found at, and the sources the search went through before are the empty "
			+ "group with no planner call, equal to the one built whole; with none, every "
			+ "grenade group is the empty one the same way.",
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
	inv.facing = (H_JAMB - I_AT).normalized()
	if not t.require(await _sees_two(t, brain), "set-up: the invader sees both householders"):
		return
	_found(t, perception, brain.get("goal"))
	inv.global_position = FAR
	await t.frames(3)
	_none(t, perception, brain.get("goal"))


## A throw exists: the search, then the grenade piece's steps, leave the throws at the hostile it
## was found at built; the sources it went through before are none, as the whole build says.
func _found(t: TestContext, perception: Node, goal: String) -> void:
	var engaged: int = t.actor(&"h").get_instance_id()  # an NPC with none analyses one hostile
	var whole: Snapshot = perception.sense(goal, "", engaged)
	var snap: Snapshot = perception.sense(goal, "", engaged)
	t.check(snap.targets().size() >= 2, "found: two hostiles are given full analysis")
	var units := _prepare(snap)
	if not t.require(snap.facts().get("grenade_ready", false), "found: the search finds a throw"):
		return
	t.check(units > 0, "found: the grenade piece has throws to build")
	var memo: Dictionary = snap.context().caches.throw_memo
	var source: int = memo["source"]
	var passed: Array = memo["passed"]
	t.check(_holds_throws(snap, source), "found: the throws at the source are built")
	var plans := GrenadeArc.plans
	for id in snap.targets():
		if id in passed:
			t.expect_eq(
				snap.group("grenade_throws", id), whole.group("grenade_throws", id),
				"found: the throws at hostile %d, passed by the search, are the whole build's" % id,
			)
		elif id != source:
			t.check(
				not _holds_throws(snap, id),
				"found: the throws at hostile %d, past the source, wait for the walk" % id,
			)
	t.expect_eq(
		GrenadeArc.plans,
		plans,
		"found: reading the passed ones asks the arc planner nothing",
	)


## No throw exists: every group is the empty one, no plan asked, equal to the whole build's.
func _none(t: TestContext, perception: Node, goal: String) -> void:
	var whole: Snapshot = perception.sense(goal, "", 0)
	var want := {}
	for id in whole.targets():
		want[id] = whole.group("grenade_throws", id)
	var shots_want: Dictionary = whole.group("grenade_throws")
	var snap: Snapshot = perception.sense(goal, "", 0)
	var units := _prepare(snap)
	if not t.require(snap.facts().get("grenade_ready", true) == false, "none: no throw exists"):
		return
	t.expect_eq(units, 0, "none: the grenade piece has nothing to build")
	t.expect_eq(snap.built(), [], "none: and no group is built ahead of the walk")
	var plans := GrenadeArc.plans
	for id in snap.targets():
		t.expect_eq(
			snap.group("grenade_throws", id), want[id],
			"none: the throws at hostile %d are the whole build's" % id,
		)
	t.expect_eq(snap.group("grenade_throws"), shots_want, "none: the shots' throws too")
	t.expect_eq(GrenadeArc.plans, plans, "none: reading them asks the arc planner nothing")


## The throw search and the throws it found (a decision below the root), run to the end: how many
## steps of group work there were, finishes among them.
func _prepare(snap: Snapshot) -> int:
	var steps: RefCounted = snap.prepare(false)
	var units := 0
	var guard := 0
	while steps.next_kind() != Kind.DONE and guard < 500:
		units += 1 if steps.next_kind() in [Kind.GROUP_UNIT, Kind.GROUP_FINISH] else 0
		steps.step()
		guard += 1
	return units


## Whether `snap` holds the throws at source `id` (a hostile given full analysis, or the shots'
## origin, `Snapshot.GLOBAL`).
func _holds_throws(snap: Snapshot, id: int) -> bool:
	if id == Snapshot.GLOBAL:
		return snap.options().has("grenade_throws")
	return (snap.options()["per_target"][id] as Dictionary).has("grenade_throws")


func _sees_two(t: TestContext, brain: Node) -> bool:
	return await t.until(
		func() -> bool:
			return (brain.debug_state().get("contacts", []) as Array).filter(
				func(c): return c.get("hostile", false)
			).size() >= 2,
		3.0,
	)
