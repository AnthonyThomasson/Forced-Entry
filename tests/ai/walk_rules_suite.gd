extends UnitSuite
## Native unit suite (pure logic): the walk's rules over each primitive at each stage of its walk,
## with no world: which walk an order replaces (`docs/leadership.md` LD6), which re-plans when a
## body seals it, which keeps out of the doorway views (`docs/tactical-entry.md` E18), which the
## entry guard reads (E9), which the leash break waits for (LD23) and which is run. The expected
## answers are the specs' and the `domain-ai` behaviour skills'.

const Probe := preload("res://tests/_ai/walk_probe.gd")
const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")


## The cases of `cases` (name -> what puts the leaf on a fresh stand-in behaviour) whose answer to
## `ask` is not `want`: none.
func _expect(want: bool, ask: Callable, cases: Dictionary) -> void:
	var wrong: Array = cases.keys().filter(
		func(case: String) -> bool:
			var behavior: Probe.FakeBehavior = auto_free(Probe.behavior())
			cases[case].call(behavior)
			return ask.call(behavior) != want,
	)
	assert_array(wrong).override_failure_message("not %s: %s" % [want, wrong]).is_empty()


func _walking(behavior: Probe.FakeBehavior) -> bool:
	return behavior.task.module(behavior).walking()


## Whether an order being decided on stops the leaf's walk.
func _order_stops(behavior: Probe.FakeBehavior) -> bool:
	behavior.orders.await_next(true)
	return behavior.orders.stops_walk(behavior.task.module(behavior))


## `put`'s leaf, chosen under COMBAT.
func _in_a_fight(put: Callable) -> Callable:
	return func(behavior: Probe.FakeBehavior) -> void:
		behavior.combat_chosen = true
		put.call(behavior)


## Whether a block read on the walk ends the leaf (it re-plans).
func _re_plans(behavior: Probe.FakeBehavior) -> bool:
	behavior.task.module(behavior).way_blocked()
	return behavior.task.resolved


func _keeps_out(behavior: Probe.FakeBehavior) -> bool:
	return behavior.entries.keeps_out_of_views()


## Whether the entry guard reads the walk ahead of a stepping NPC.
func _guard_reads(behavior: Probe.FakeBehavior) -> bool:
	behavior.host.character.movement.move_input = Vector2.RIGHT
	behavior.entries.guard()
	return behavior.host.loco.paths_read > 0


func _waited_for(behavior: Probe.FakeBehavior) -> bool:
	return behavior.orders.walk_pending()


## Whether a stepping NPC under fire, far from where it goes, runs.
func _runs(behavior: Probe.FakeBehavior) -> bool:
	behavior.host.perception.shot_at = true
	behavior.host.character.movement.move_input = Vector2.RIGHT
	var squad: Probe.FakeSquad = auto_free(Probe.FakeSquad.new())
	behavior.orders.squad = squad
	return behavior.gait.should_run()


func test_a_move_that_has_arrived_is_on_no_walk() -> void:
	_expect(true, _walking, {
		"move on its way": func(b): Probe.move(b),
		"search covering its room": func(b): Probe.covering(b),
	})
	_expect(false, _walking, {
		"move arrived": func(b): Probe.move(b, false, true),
		"search done with its room": func(b):
			Probe.covering(b)
			b.task.resolved = true,
	})


func test_an_order_stops_a_walk() -> void:
	_expect(true, _order_stops, {
		"move on its way": func(b): Probe.move(b),
		"search covering its room": func(b): Probe.covering(b),
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"ambush walking": func(b): Probe.post(b, &"ambush", &"walking"),
		"follow walking": func(b): Probe.follow(b, false),
		"a throw's walk, a COMBAT one": _in_a_fight(func(b): Probe.throw(b, Throw.Stage.WALK)),
		"a guard's detour approaching in a fight":
		_in_a_fight(func(b): Probe.entry(b, EntryState.Doing.APPROACHING)),
	})


func test_an_order_stops_no_fight_and_nothing_off_a_walk() -> void:
	_expect(false, _order_stops, {
		"move under COMBAT": _in_a_fight(func(b): Probe.move(b)),
		"engage on its way": _in_a_fight(func(b): Probe.leaf(b, &"engage")),
		"engage repositioning": _in_a_fight(func(b): Probe.leaf(b, &"engage", {}, true)),
		"melee": _in_a_fight(func(b): Probe.leaf(b, &"melee")),
		"throw closing on its spot": _in_a_fight(func(b): Probe.throw(b, Throw.Stage.AIM)),
		"move arrived": func(b): Probe.move(b, false, true),
		"entry stacked": func(b): Probe.entry(b, EntryState.Doing.STACKED),
		"hold": func(b): Probe.leaf(b, &"hold"),
		"reload": func(b): Probe.leaf(b, &"reload"),
		"a committed walk": func(b):
			b.committed_now = true
			Probe.move(b),
	})


func test_a_sealed_walk_re_plans() -> void:
	_expect(true, _re_plans, {
		"move on its way": func(b): Probe.move(b),
		"search covering its room": func(b): Probe.covering(b),
		"engage on its way": func(b): Probe.leaf(b, &"engage"),
		"engage repositioning": func(b): Probe.leaf(b, &"engage", {}, true),
		"melee": func(b): Probe.leaf(b, &"melee"),
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"ambush pushed off": func(b): Probe.post(b, &"ambush", &"pushed_off"),
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK),
		"throw closing on its spot": func(b): Probe.throw(b, Throw.Stage.AIM),
	})


func test_a_block_read_off_a_walk_changes_nothing() -> void:
	_expect(false, _re_plans, {
		"move arrived": func(b): Probe.move(b, false, true),
		"interact in reach": func(b): Probe.interact(b, &"in_reach"),
		"interact using": func(b): Probe.interact(b, &"using"),
		"interact, its object gone": func(b): Probe.interact(b, &"gone"),
		"defend holding its post": func(b): Probe.post(b, &"defend", &"holding"),
		"ambush holding its post": func(b): Probe.post(b, &"ambush", &"holding"),
		"throw winding up": func(b): Probe.throw(b, Throw.Stage.WINDUP),
		"hold": func(b): Probe.leaf(b, &"hold"),
		"reload": func(b): Probe.leaf(b, &"reload"),
	})


func test_a_sealed_follower_stands_where_it_is_held() -> void:
	var behavior: Probe.FakeBehavior = auto_free(Probe.behavior())
	Probe.follow(behavior, false).way_blocked()
	assert_bool(behavior.task.arrived).is_true()
	assert_bool(behavior.task.resolved).is_false()


func test_a_guarded_walk_keeps_out_of_the_views() -> void:
	_expect(true, _keeps_out, {
		"move on its way": func(b): Probe.move(b),
		"search covering its room": func(b): Probe.covering(b),
		"engage on its way": func(b): Probe.leaf(b, &"engage"),
		"engage repositioning": func(b): Probe.leaf(b, &"engage", {}, true),
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"defend pushed off": func(b): Probe.post(b, &"defend", &"pushed_off"),
		"ambush walking": func(b): Probe.post(b, &"ambush", &"walking"),
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK),
		"entry approaching": func(b): Probe.entry(b, EntryState.Doing.APPROACHING),
	})
	_expect(false, _keeps_out, {
		"retreat": func(b): Probe.leaf(b, &"move", { "entry_guard": false }),
		"melee": func(b): Probe.leaf(b, &"melee"),
		"follow walking": func(b): Probe.follow(b, false),
		"hold": func(b): Probe.leaf(b, &"hold"),
		"reload": func(b): Probe.leaf(b, &"reload"),
		"throw closing on its spot": func(b): Probe.throw(b, Throw.Stage.AIM),
		"entry stacked": func(b): Probe.entry(b, EntryState.Doing.STACKED),
	})


func test_a_leaf_off_its_walk_keeps_out_of_nothing() -> void:
	_expect(false, _keeps_out, {
		"move arrived": func(b): Probe.move(b, false, true),
		"interact in reach": func(b): Probe.interact(b, &"in_reach"),
		"interact using": func(b): Probe.interact(b, &"using"),
		"interact, its object gone": func(b): Probe.interact(b, &"gone"),
		"defend holding its post": func(b): Probe.post(b, &"defend", &"holding"),
		"ambush holding its post": func(b): Probe.post(b, &"ambush", &"holding"),
	})


func test_a_walk_with_the_guard_off_keeps_out_of_nothing() -> void:
	_expect(false, _keeps_out, {
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK, { "entry_guard": false }),
		"entry approaching":
		func(b): Probe.entry(b, EntryState.Doing.APPROACHING, { "entry_guard": false }),
	})


func test_the_entry_guard_reads_the_walks_it_covers() -> void:
	_expect(true, _guard_reads, {
		"move on its way": func(b): Probe.move(b),
		"engage on its way": func(b): Probe.leaf(b, &"engage"),
		"engage repositioning": func(b): Probe.leaf(b, &"engage", {}, true),
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK),
	})
	_expect(false, _guard_reads, {
		"move arrived": func(b): Probe.move(b, false, true),
		"search covering its room": func(b): Probe.covering(b),
		"retreat": func(b): Probe.leaf(b, &"move", { "entry_guard": false }),
		"melee": func(b): Probe.leaf(b, &"melee"),
		"follow walking": func(b): Probe.follow(b, false),
		"defend holding its post": func(b): Probe.post(b, &"defend", &"holding"),
		"throw closing on its spot": func(b): Probe.throw(b, Throw.Stage.AIM),
	})


func test_the_entry_guard_reads_no_walk_of_an_interaction_off_its_walk() -> void:
	_expect(false, _guard_reads, {
		"interact in reach": func(b): Probe.interact(b, &"in_reach"),
		"interact using": func(b): Probe.interact(b, &"using"),
		"interact, its object gone": func(b): Probe.interact(b, &"gone"),
	})


func test_the_leash_break_waits_for_a_walk_not_yet_there() -> void:
	_expect(true, _waited_for, {
		"move on its way": func(b): Probe.move(b),
		"engage on its way": func(b): Probe.leaf(b, &"engage"),
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK),
	})
	_expect(false, _waited_for, {
		"move arrived": func(b): Probe.move(b, false, true),
		"search covering its room": func(b): Probe.covering(b),
		"engage repositioning": func(b): Probe.leaf(b, &"engage", {}, true),
		"melee": func(b): Probe.leaf(b, &"melee"),
		"a guard's detour approaching":
		func(b): Probe.entry(b, EntryState.Doing.APPROACHING),
		"throw closing on its spot": func(b): Probe.throw(b, Throw.Stage.AIM),
		"hold": func(b): Probe.leaf(b, &"hold"),
		"defend holding its post": func(b): Probe.post(b, &"defend", &"holding"),
		"follow at its spot": func(b): Probe.follow(b, true),
		"interact in reach": func(b): Probe.interact(b, &"in_reach"),
	})


func test_the_leash_break_waits_for_a_walk_to_an_object_a_post_or_a_spot() -> void:
	_expect(true, _waited_for, {
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"ambush walking": func(b): Probe.post(b, &"ambush", &"walking"),
		"follow walking": func(b): Probe.follow(b, false),
	})


func test_only_a_walk_that_may_be_run_is_run() -> void:
	_expect(true, _runs, {
		"move on its way": func(b): Probe.move(b),
		"engage on its way": func(b): Probe.leaf(b, &"engage"),
		"melee": func(b): Probe.leaf(b, &"melee"),
		"defend walking": func(b): Probe.post(b, &"defend", &"walking"),
		"ambush walking": func(b): Probe.post(b, &"ambush", &"walking"),
		"follow walking": func(b): Probe.follow(b, false),
	})
	_expect(false, _runs, {
		"move arrived": func(b): Probe.move(b, false, true),
		"search on its way": func(b): Probe.move(b, true),
		"search covering its room": func(b): Probe.covering(b),
		"engage in position": func(b): Probe.leaf(b, &"engage", {}, true),
		"interact walking": func(b): Probe.interact(b, &"walking"),
		"throw walking": func(b): Probe.throw(b, Throw.Stage.WALK),
		"entry approaching": func(b): Probe.entry(b, EntryState.Doing.APPROACHING),
		"defend holding its post": func(b): Probe.post(b, &"defend", &"holding"),
		"follow at its spot": func(b): Probe.follow(b, true),
		"hold": func(b): Probe.leaf(b, &"hold"),
		"reload": func(b): Probe.leaf(b, &"reload"),
	})
