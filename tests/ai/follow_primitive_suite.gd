extends UnitSuite
## Native unit suite (pure logic): the `follow` primitive's module stepped alone, with no world,
## over a stand-in locomotion, perception and squad (`tests/_ai/walk_probe.gd`). What a follower
## does is `docs/leadership.md` LD20 to LD22; the game tests `ai/movement/follow_*` prove it in a
## world. The numbers are the spec's (LD21).

const Probe := preload("res://tests/_ai/walk_probe.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const FakeCharacter := Probe.StandIns.FakeCharacter
## LD21's distances (px): the walk is over within `ARRIVE` of its spot, is re-aimed once the spot
## has moved `RETARGET`, and a follower runs from `FALLEN` behind it until within `CAUGHT_UP`.
const ARRIVE := 10.0
const RETARGET := 20.0
const FALLEN := 45.0
const CAUGHT_UP := 20.0
## Where the squad first puts the follower's spot.
const SPOT := Vector2(400, 100)


## A stand-in behaviour, running nothing yet.
func _behavior() -> Probe.FakeBehavior:
	return auto_free(Probe.behavior())


## A stand-in behaviour running `follow`, its squad giving `SPOT`.
func _follower() -> Probe.FakeBehavior:
	var behavior := _behavior()
	var squad: Probe.FakeSquad = auto_free(Probe.FakeSquad.new())
	squad.spot = SPOT
	behavior.orders.squad = squad
	Probe.follow(behavior, false)
	return behavior


func _step(behavior: Probe.FakeBehavior) -> void:
	behavior.task.module(behavior).step(0.1)


## One tick of a follower standing `behind` px short of its spot and stepping: whether it runs.
func _runs_from(behavior: Probe.FakeBehavior, behind: float) -> bool:
	behavior.host.character.position = SPOT - Vector2(behind, 0)
	_step(behavior)
	behavior.host.character.movement.move_input = Vector2.RIGHT
	return behavior.gait.should_run()


func test_it_walks_to_its_spot() -> void:
	var behavior := _follower()
	_step(behavior)
	assert_array(behavior.host.loco.walks).is_equal([[SPOT, ARRIVE]])
	assert_bool(behavior.task.arrived).is_false()


func test_it_re_aims_only_once_its_spot_has_moved() -> void:
	var behavior := _follower()
	_step(behavior)
	behavior.orders.squad.spot = SPOT + Vector2(0, RETARGET - 1.0)
	_step(behavior)
	behavior.orders.squad.spot = SPOT + Vector2(0, RETARGET + 1.0)
	_step(behavior)
	var aimed: Array = behavior.host.loco.walks.map(func(walk: Array) -> Vector2: return walk[0])
	assert_array(aimed).is_equal([SPOT, SPOT, SPOT + Vector2(0, RETARGET + 1.0)])


func test_a_follower_not_fallen_a_place_behind_walks() -> void:
	assert_bool(_runs_from(_follower(), FALLEN - 1.0)).is_false()


func test_a_follower_fallen_behind_runs_until_it_has_caught_up() -> void:
	var behavior := _follower()
	assert_bool(_runs_from(behavior, FALLEN + 1.0)).is_true()
	assert_bool(_runs_from(behavior, CAUGHT_UP + 1.0)).is_true()
	assert_bool(_runs_from(behavior, CAUGHT_UP - 1.0)).is_false()
	# Caught up, it walks again until it has fallen a place behind.
	assert_bool(_runs_from(behavior, CAUGHT_UP + 1.0)).is_false()


func test_catching_up_it_walks_on_to_its_live_spot() -> void:
	var behavior := _follower()
	assert_bool(_runs_from(behavior, FALLEN + 1.0)).is_true()
	# Its spot has moved on, short of a re-aim: at the old aim it is still farther than caught up.
	var live := SPOT + Vector2(RETARGET - 1.0, 0)
	behavior.orders.squad.spot = live
	behavior.host.character.position = SPOT - Vector2(ARRIVE - 1.0, 0)
	_step(behavior)
	assert_bool(behavior.task.arrived).is_false()
	assert_array(behavior.host.loco.walks.back()).is_equal([live, ARRIVE])


func test_at_its_spot_it_stands_facing_away_from_its_leader() -> void:
	var behavior := _follower()
	var lead := SPOT + Vector2(0, -80)
	behavior.host.perception.confinement.leash_center = lead
	behavior.host.character.position = SPOT
	behavior.host.character.movement.move_input = Vector2.RIGHT
	behavior.host.combat.low = true
	_step(behavior)
	assert_bool(behavior.task.arrived).is_true()
	assert_array(behavior.host.loco.walks).is_empty()
	assert_vector(behavior.host.character.movement.move_input).is_equal(Vector2.ZERO)
	var gaze: Vector2 = behavior.host.character.movement.aim_point - SPOT
	assert_vector(gaze.normalized()).is_equal_approx(Vector2.DOWN, Vector2(0.001, 0.001))
	# Only just stopped, it does not top up yet (LD22).
	assert_int(behavior.host.combat.top_offs).is_equal(0)


func test_with_its_spot_lost_it_falls_to_hold() -> void:
	var behavior := _follower()
	_step(behavior)
	behavior.orders.squad.spot = Vector2.INF
	behavior.host.character.movement.move_input = Vector2.RIGHT
	_step(behavior)
	var task: RunningLeaf = behavior.task
	assert_str(task.primitive).is_equal("hold")
	assert_bool(task.resolved).is_true()
	assert_vector(behavior.host.character.movement.move_input).is_equal(Vector2.ZERO)


func test_a_follower_whose_squad_is_freed_drops_to_hold() -> void:
	var behavior := _behavior()
	var character: FakeCharacter = auto_free(FakeCharacter.new())
	character.movement.move_input = Vector2.RIGHT
	behavior.host.character = character
	var squad := Node.new()
	behavior.orders.squad = squad
	squad.free()
	behavior.task.primitive = &"follow"
	behavior.task.module(behavior).step(0.1)
	assert_str(behavior.task.primitive).is_equal("hold")
	assert_bool(behavior.task.resolved).is_true()
	assert_vector(character.movement.move_input).is_equal(Vector2.ZERO)
