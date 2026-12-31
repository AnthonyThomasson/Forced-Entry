extends GameTest
## #345: civilians join and leave a match two hundred times over, some of them while fleeing or
## hiding, and nothing is left behind: the crowd, the world's characters, nodes, orphans and twins,
## the spots taken, the searches waiting and the spawn orders are back where they began, and the
## log is clean (a logged error or warning fails a test).

const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
const State := preload("res://scenes/ai/civilian/civilian_flight.gd").State
const SEED := 23
const PLAN := "garage_home"
## Civilians of the match before the rounds.
const STARTING := 10
## Joins (and as many leaves), in batches of `BATCH`.
const ROUNDS := 200
const BATCH := 8
## Frames between the shot a batch hears and the leaving, a different wait each batch, so that some
## are caught searching, some running and some hidden.
const WAITS := [2, 20, 90, 300, 600]
## How far (px) from a joiner the shot it is to flee sounds.
const NEAR := 150.0


func describe() -> Dictionary:
	return {
		"name": "200 civilians join and leave and nothing is left behind",
		"description": "Batches join a district match, hear a shot and leave while searching, "
			+ "running or hidden; every count is back where it began.",
		"tags": ["setup", "match", "district", "civilian", "spawn", "flight"],
		"timeout": 420.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, PLAN)
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": STARTING },
	)
	s.set_static(CivilianFlightTuning, &"quiet_time", 600.0)


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	var crowd := handle.crowd
	if not t.require(crowd.civilians.size() == STARTING, "premise: the starting crowd"):
		return
	# The starting crowd hears the same shots: it leaves first, so that only joiners are counted.
	for civilian: Node in crowd.civilians.duplicate():
		crowd.leave(civilian)
	await t.seconds(1.0)
	var before := _counts(t)
	var gone := {}
	var caught := {}
	if not await _rounds(t, gone, caught):
		return
	await t.seconds(1.0)
	t.expect_eq(gone.size(), ROUNDS, "that many left")
	for state: int in [State.SEARCHING, State.RUNNING, State.HIDING]:
		t.check(caught.has(state), "some left while %s" % State.find_key(state))
	var after := _counts(t)
	for what: String in before:
		t.expect_eq(after[what], before[what], what)
	var forgotten := gone.keys().all(
		func(id: int) -> bool: return WorldRng.order_of(id) >= WorldRng.GONE,
	)
	t.check(forgotten, "none of those that left has a spawn order")
	# The match still takes one.
	t.check(crowd.join() != null, "one joins afterwards")


## Join and leave `ROUNDS` civilians in batches, each batch hearing a shot and leaving after its
## own wait; notes each one's id in `gone` and what each was doing in `caught`. False when one
## could not join.
func _rounds(t: TestContext, gone: Dictionary, caught: Dictionary) -> bool:
	var crowd: MatchCivilians = t.world.match_handle.crowd
	var batch := 0
	while gone.size() < ROUNDS:
		var joined: Array = []
		for i in mini(BATCH, ROUNDS - gone.size()):
			var civilian: Node2D = crowd.join()
			if not t.require(civilian != null, "round %d: one joins" % (gone.size() + i)):
				return false
			joined.append(civilian)
		await t.frames(2)
		for civilian: Node2D in joined:
			EventBus.post(&"shot", { "position": civilian.global_position + Vector2(NEAR, 0) })
		await t.frames(WAITS[batch % WAITS.size()])
		batch += 1
		for civilian: Node2D in joined:
			var state: int = civilian.get_node(^"CivilianController")._flight.state
			caught[state] = int(caught.get(state, 0)) + 1
			gone[civilian.get_instance_id()] = true
			crowd.leave(civilian)
		await t.frames(2)
	return true


## What must not grow. The nodes are the whole process's but for the `Sound` autoload's voices: a
## pool of its own, filled as the first sounds play and kept.
func _counts(t: TestContext) -> Dictionary:
	var handle: MatchHandle = t.world.match_handle
	var voices := t.world.get_tree().root.get_node(^"Sound").find_children("*", "", true, false)
	return {
		"listed": handle.crowd.civilians.size(),
		"characters": t.world.get_tree().get_nodes_in_group(&"characters").size(),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - voices.size(),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"twins": handle.twins.bodies().size(),
		"taken spots": handle.crowd._spots._taken.size(),
		"queued searches": Search._queue.size(),
		"spawn orders": WorldRng._orders.size(),
	}
