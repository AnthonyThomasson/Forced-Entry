extends GameTest
## #345, docs/civilians.md CV18: a civilian is taken out by a listener of the very shot it is about
## to hear (one that listened before it joined, so that the civilian is still told of the shot).
## Nothing comes of the shot: no search of it waits for a turn, and it takes no spot.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
const State := preload("res://scenes/ai/civilian/civilian_flight.gd").State
## On the house's north sidewalk, and the shot along it.
const NORTH := Vector2(-200, -800)
const SHOT := NORTH + Vector2(250, 0)
## More units a frame than any search asks.
const UNBOUNDED := 1_000_000


func describe() -> Dictionary:
	return {
		"name": "A civilian that leaves on the shot it hears starts no flight",
		"description": "A listener takes a civilian out as the shot is posted: no search of its "
			+ "waits, and no spot stays taken.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()


func run(t: TestContext) -> void:
	await t.frames(5)
	var crowd: MatchCivilians = t.world.match_handle.crowd
	var stays := crowd.join(NORTH)
	await t.frames(5)
	EventBus.post(&"shot", { "position": SHOT })
	await t.frames(2)
	if not t.require(_flight(stays).state != State.CALM, "premise: one that stays flees it"):
		return
	crowd.leave(stays)
	await t.frames(3)

	var units := CivilianFlightTuning.units_per_frame
	# With no unit served, a search begun would still wait.
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", 0)
	await _leaves_on_the_shot(t)
	t.expect_eq(Search._queue.size(), 0, "no search of it waits")
	# With all served at once, a search begun takes its spot in the frame it starts.
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", UNBOUNDED)
	await _leaves_on_the_shot(t)
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", units)
	await t.seconds(1.0)
	t.check(crowd._spots._taken.is_empty(), "no spot stays taken: %s" % [crowd._spots._taken])


## A civilian joins, and a listener from before it joined takes it out as a shot is posted.
func _leaves_on_the_shot(t: TestContext) -> void:
	var crowd: MatchCivilians = t.world.match_handle.crowd
	var joined := {}
	var take_out := func(topic: StringName, _data: Dictionary) -> void:
		if topic == &"shot":
			crowd.leave(joined["civilian"])
	EventBus.posted.connect(take_out)
	joined["civilian"] = crowd.join(NORTH)
	await t.frames(5)
	# Posted before the civilian's tick of this frame, which it still has.
	EventBus.post(&"shot", { "position": SHOT })
	EventBus.posted.disconnect(take_out)
	t.check(crowd.civilians.is_empty(), "premise: it is taken out")
	await t.frames(3)


## The flight of `civ`'s controller.
func _flight(civ: Node2D) -> RefCounted:
	return civ.get_node(^"CivilianController")._flight
