extends GameTest
## `Snapshot.prepare`'s one stepper builds, in order, the groups the root reads (the entries, a stun
## being carried, then the leads), the search for a throw, and the throws at the source it found
## one at; nothing is worked out before a step is asked for, and a decision that starts below the
## root gets no groups of the root's. The decision job runs it as its prepare stage
## (`decision-job.md`).
##
## The Terrace house of `ai/decision/throw_piece_matches_whole`: an invader with a frag and a stun
## outside the back door, and a householder in the kitchen it sees through the doorway off its axis
## (no lob from the hand clears the jamb, so the search takes steps).

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const Kind := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd").Kind
const Builder := preload("res://tests/_ai/snapshot_builder_probe.gd")
const I_AT := Vector2(960, 190)
const H_JAMB := Vector2(660, 120)


func describe() -> Dictionary:
	return {
		"name": "The prepare steps build the root's groups, the search and the throws, in order",
		"description": "Nothing is worked out before a step is asked for; then the entries and "
			+ "leads, the throw search and the throws it found; below the root, no groups of "
			+ "the root's.",
		"tags": ["ai", "decision", "grenade", "snapshot"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s, false)
	s.von_script([])
	s.switch(&"ai.callouts", false)
	s.switch(&"ai.hostile_on_trespass", false)
	s.actor(&"i", &"invader", I_AT, { "movement:speed": 0.0, "facing": Vector2.LEFT })
	GrenadeAi.hostile(s, &"h", H_JAMB, Maps.DOOR_BACK)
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
	var seen := await t.until(
		func() -> bool:
			return (brain.debug_state().get("contacts", []) as Array).any(
				func(c): return c.get("hostile", false)
			),
		3.0,
	)
	if not t.require(seen, "set-up: the invader sees the householder"):
		return
	_from_the_root(t, perception.sense(brain.get("goal"), "", 0))
	_below_the_root(t, perception.sense(brain.get("goal"), "", 0))


## The runs of a decision that starts at the root: the groups, the search, the throws.
func _from_the_root(t: TestContext, snap: Snapshot) -> void:
	var counted: Dictionary = SnapshotCounts.built.duplicate()
	var steps: RefCounted = snap.prepare(true)
	t.expect_eq(SnapshotCounts.built, counted, "nothing is worked out before a step is asked for")
	var runs: Array = []
	var early := false
	var guard := 0
	while steps.next_kind() != Kind.DONE and guard < 500:
		var of: String = (Kind.keys()[steps.next_kind()] as String).get_slice("_", 0)
		if runs.is_empty() or runs.back() != of:
			runs.append(of)
		var searches: int = SnapshotCounts.built.get("grenade_ready", 0)
		early = early or (runs == ["GROUP"] and searches != counted.get("grenade_ready", 0))
		steps.step()
		guard += 1
	t.expect_eq(runs, ["GROUP", "THROW", "GROUP"], "the groups, the search, the throws")
	t.check(not early, "no search is begun while the root's groups are being built")
	t.expect_eq(
		Builder.builder_of(snap).built,
		["entries", "leads", _found(snap)],
		"what is built, in order",
	)


## A decision that starts below the root: the search and the throws, no groups of the root's.
func _below_the_root(t: TestContext, snap: Snapshot) -> void:
	var steps: RefCounted = snap.prepare(false)
	var guard := 0
	while steps.next_kind() != Kind.DONE and guard < 500:
		steps.step()
		guard += 1
	t.expect_eq(Builder.builder_of(snap).built, [_found(snap)], "below the root, the throws alone")


## The grenade group at the source `snap`'s throw search found a throw at, as `built` names it.
func _found(snap: Snapshot) -> String:
	var demand: RefCounted = Builder.builder_of(snap)
	return "grenade_throws:%d" % demand.throws.memo_of(demand.ctx).get("source", 0)
