extends UnitSuite
## Native unit suite for General's `StaticLedger`, architecture interface 11: the one list of what a
## test changed. `UnitSuite` arms it before each case and restores it after; `override` sets any
## object's property, `on_restore` registers a reset and `restore` undoes both.

const TestWorldScript := preload("res://scenes/testing/test_world.gd")
const Probe := preload("res://tests/_general/static_ledger_probe.gd")

## What the first case of the pair found before it overrode anything.
var _cap_was := 0
var _blood_was := false
## How often `_count_a_run` ran.
var _method_runs := 0


## First of an ordered pair (gdUnit runs a suite's cases in the order written): overrides left to
## `UnitSuite.after_test`.
func test_pair_1_leaves_its_overrides_to_the_suite() -> void:
	_cap_was = Despawner.max_scene_objects
	_blood_was = BloodConfig.enabled
	StaticLedger.override(Despawner, &"max_scene_objects", _cap_was + 7)
	StaticLedger.override(BloodConfig, &"enabled", not _blood_was)
	assert_int(Despawner.max_scene_objects).is_equal(_cap_was + 7)
	assert_bool(BloodConfig.enabled).is_equal(not _blood_was)


## Second of the pair: the case before it left nothing behind.
func test_pair_2_finds_them_undone() -> void:
	assert_int(_cap_was).override_failure_message("premise: the first case ran").is_greater(0)
	assert_int(Despawner.max_scene_objects).is_equal(_cap_was)
	assert_bool(BloodConfig.enabled).is_equal(_blood_was)


## Resets and overrides are one list, undone newest first: each reset sees what was overridden
## before it was registered and nothing overridden after.
func test_overrides_and_resets_are_undone_newest_first() -> void:
	var cap_was := Despawner.max_scene_objects
	var speed_was := Engine.time_scale
	var seen: Array = []
	var early := func() -> void: seen.append(["early", Despawner.max_scene_objects])
	var late := func() -> void: seen.append(["late", Despawner.max_scene_objects])
	StaticLedger.on_restore(early)
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	StaticLedger.on_restore(late)
	StaticLedger.override(Despawner, &"max_scene_objects", 9)
	StaticLedger.override(Engine, &"time_scale", speed_was + 0.5)
	assert_float(Engine.time_scale).is_equal(speed_was + 0.5)
	StaticLedger.restore()
	assert_array(seen).is_equal([["late", 7], ["early", cap_was]])
	assert_int(Despawner.max_scene_objects).is_equal(cap_was)
	assert_float(Engine.time_scale).is_equal(speed_was)


## A reset registered twice runs once, and a restore clears the list: the next runs nothing.
func test_a_reset_registered_twice_runs_once() -> void:
	var runs: Array = []
	var once := func() -> void: runs.append(1)
	StaticLedger.on_restore(once)
	StaticLedger.on_restore(once)
	StaticLedger.restore()
	assert_int(runs.size()).is_equal(1)
	StaticLedger.restore()
	assert_int(runs.size()).is_equal(1)
	StaticLedger.on_restore(once)
	StaticLedger.restore()
	assert_int(runs.size()).override_failure_message("registered again after a restore") \
		.is_equal(2)


## A method registers once too, however often it is named (a domain's static one: the harness pair
## `static_ledger_b_test`).
func test_a_method_named_twice_runs_once() -> void:
	_method_runs = 0
	StaticLedger.on_restore(_count_a_run)
	StaticLedger.on_restore(_count_a_run)
	StaticLedger.restore()
	assert_int(_method_runs).is_equal(1)


func _count_a_run() -> void:
	_method_runs += 1


## Disarmed, as in a match, the ledger records nothing: `override` only sets, and a reset is never
## run.
func test_disarmed_it_records_nothing() -> void:
	var cap_was := Despawner.max_scene_objects
	var runs: Array = []
	StaticLedger.disarm()
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	StaticLedger.on_restore(func() -> void: runs.append(1))
	StaticLedger.restore()
	assert_int(Despawner.max_scene_objects).is_equal(7)
	assert_array(runs).is_empty()
	StaticLedger.override(Despawner, &"max_scene_objects", cap_was)


## `restore` from a `mark` undoes what was listed after it and keeps the rest.
func test_restore_from_a_mark_keeps_what_was_listed_before_it() -> void:
	var cap_was := Despawner.max_scene_objects
	var speed_was := Engine.time_scale
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	var since := StaticLedger.mark()
	StaticLedger.override(Engine, &"time_scale", speed_was + 0.5)
	StaticLedger.restore(since)
	assert_float(Engine.time_scale).is_equal(speed_was)
	assert_int(Despawner.max_scene_objects).is_equal(7)
	StaticLedger.restore()
	assert_int(Despawner.max_scene_objects).is_equal(cap_was)


## `put_back` from a `mark` ends a temporary retune: the overrides listed after the mark are undone
## and no reset runs, so a unit the wall fade held before it stays held (it is told on the edge
## only, `FadeHold`: nothing would hold it again). The resets run at the `restore` that reaches
## them.
func test_put_back_undoes_the_overrides_and_runs_no_reset() -> void:
	var cap_was := Despawner.max_scene_objects
	var speed_was := Engine.time_scale
	var runs: Array = []
	var once := func() -> void: runs.append(1)
	FadedTwins.hold(1, 0, Vector2.ZERO, Vector2.RIGHT, Vector2(10, 10))
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	var since := StaticLedger.mark()
	StaticLedger.override(Engine, &"time_scale", speed_was + 0.5)
	StaticLedger.on_restore(once)
	FadedTwins.hold(2, 0, Vector2.ZERO, Vector2.RIGHT, Vector2(10, 10))
	StaticLedger.override(Engine, &"time_scale", speed_was + 1.0)
	StaticLedger.put_back(since)
	assert_float(Engine.time_scale).is_equal(speed_was)
	assert_int(Despawner.max_scene_objects).is_equal(7)
	assert_array(runs).is_empty()
	assert_bool(FadedTwins.holds(1, Vector2.ZERO)).is_true()
	assert_int(FadedTwins.count()).is_equal(2)
	StaticLedger.restore()
	assert_int(Despawner.max_scene_objects).is_equal(cap_was)
	assert_array(runs).is_equal([1])
	assert_int(FadedTwins.count()).is_equal(0)


## `mark` opens a new part of the list: a reset registered again past it runs when that part is
## restored (a test's second world releases what it injected, though the first had injected too),
## and one restore over both parts runs it once, at its first listing's place.
func test_a_reset_registered_again_past_a_mark_runs_with_that_part() -> void:
	var cap_was := Despawner.max_scene_objects
	var seen: Array = []
	var once := func() -> void: seen.append(Despawner.max_scene_objects)
	StaticLedger.on_restore(once)
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	var since := StaticLedger.mark()
	StaticLedger.on_restore(once)
	StaticLedger.restore(since)
	assert_array(seen).is_equal([7])
	StaticLedger.mark()
	StaticLedger.on_restore(once)
	StaticLedger.restore()
	assert_array(seen).is_equal([7, cap_was])


## A test world that was never built holds nothing of the ledger's: its restore leaves what is
## listed, and the ledger armed.
func test_an_unbuilt_worlds_restore_restores_nothing() -> void:
	var cap_was := Despawner.max_scene_objects
	StaticLedger.override(Despawner, &"max_scene_objects", 7)
	var world: Node2D = auto_free(TestWorldScript.new())
	world.restore()
	assert_int(Despawner.max_scene_objects).is_equal(7)
	assert_bool(StaticLedger.is_armed()).is_true()
	StaticLedger.restore()
	assert_int(Despawner.max_scene_objects).is_equal(cap_was)


## An override of a target freed meanwhile has nothing to put back, and logs nothing.
func test_a_freed_targets_override_is_dropped() -> void:
	var target := Node.new()
	StaticLedger.override(target, &"process_priority", 7)
	target.free()
	StaticLedger.restore()
	assert_bool(is_instance_valid(target)).is_false()


## A value the property does not take (`Object.set` silently ignores an untyped `Array` or
## `Dictionary` given to a typed static) is an error naming the target and the property, never a
## test passing on the old value. The case reads each error off the run's log itself, so the log
## gate does not fail on it.
func test_a_value_that_does_not_take_is_an_error() -> void:
	var untyped: Array = [Color.BLUE]
	_expect_not_taken(&"tints", untyped)
	assert_array(Probe.tints).is_equal([Color.RED])
	_expect_not_taken(&"weights", { &"b": 2.0 })
	assert_dict(Probe.weights).is_equal({ &"a": 1.0 })
	# unrelated types: no conversion of the value is the one the static holds
	_expect_not_taken(&"count", "none")
	_expect_not_taken(&"count", null)
	_expect_not_taken(&"cell", Vector2(1.5, 3))
	assert_int(Probe.count).is_equal(0)
	assert_that(Probe.cell).is_equal(Vector2i(1, 3))


## Override the probe's `prop` with `value` and expect the one error saying it did not take.
func _expect_not_taken(prop: StringName, value: Variant) -> void:
	TestBatch.poll_strays()
	StaticLedger.override(Probe, prop, value)
	var logged: Array = TestBatch.watch().poll(true)
	assert_int(logged.size()).override_failure_message("%s logged: %s" % [prop, logged]) \
		.is_equal(1)
	if logged.size() == 1:
		assert_str(logged[0]["message"]).contains(
			"StaticLedger: res://tests/_general/static_ledger_probe.gd did not take the value"
		).contains("'%s'" % prop)


## A value the property takes logs nothing (the log gate holds this): a typed container, one
## converted to the static's type, and the value it holds already, converted or not.
func test_a_value_that_takes_logs_nothing() -> void:
	var blue: Array[Color] = [Color.BLUE]
	StaticLedger.override(Probe, &"tints", blue)
	assert_array(Probe.tints).is_equal([Color.BLUE])
	StaticLedger.override(Probe, &"tints", blue)
	StaticLedger.override(Probe, &"scale", 2)
	StaticLedger.override(Probe, &"scale", 3)
	assert_float(Probe.scale).is_equal(3.0)
	StaticLedger.override(Probe, &"label", "as declared")
	StaticLedger.override(Probe, &"label", "renamed")
	assert_str(String(Probe.label)).is_equal("renamed")
	# converted to what the static holds already, across types
	StaticLedger.override(Probe, &"words", [])
	StaticLedger.override(Probe, &"cell", Vector2(1, 3))
	assert_int(Probe.words.size()).is_equal(0)
	assert_that(Probe.cell).is_equal(Vector2i(1, 3))
	StaticLedger.override(Probe, &"words", ["one"])
	StaticLedger.override(Probe, &"cell", Vector2(4, 5))
	assert_array(Array(Probe.words)).is_equal(["one"])
	assert_that(Probe.cell).is_equal(Vector2i(4, 5))


## Pointer registers its release where a point is injected.
func test_an_injected_pointer_is_released() -> void:
	var injected := Vector2(321.0, 123.0)
	Pointer.inject(injected)
	assert_vector(Pointer.screen_mouse(self)).is_equal(injected)
	StaticLedger.restore()
	assert_vector(Pointer.screen_mouse(self)).is_not_equal(injected)


## FadedTwins registers its clear where a unit is held.
func test_held_faded_twins_are_forgotten() -> void:
	FadedTwins.hold(1, 0, Vector2.ZERO, Vector2.RIGHT, Vector2(10, 10))
	assert_int(FadedTwins.count()).is_equal(1)
	StaticLedger.restore()
	assert_int(FadedTwins.count()).is_equal(0)
