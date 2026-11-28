extends GameTest
## #270, docs/civilians.md: a civilian's wait counts against its patience behind anyone but one
## pausing at a node: behind one walking its way it is waiting, not queued.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Steer := preload("res://scenes/ai/civilian/civilian_steer.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian queues only behind one that pauses",
		"description": "The steering of one with no room to pass: queued behind a pausing "
			+ "civilian, not behind one walking its way.",
		"tags": ["ai", "civilian", "district", "steering"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"ahead", &"civilian", Vector2(0, 200))
	s.actor(&"behind", &"puppet", Vector2(0, 260))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	var behind := t.actor(&"behind")
	behind.global_position = at * Vector2(-100, 0)
	var was := [CivilianTuning.pause_chance, CivilianTuning.pause_min, CivilianTuning.pause_max]
	CivilianTuning.pause_chance = 1.0
	CivilianTuning.pause_min = 20.0
	CivilianTuning.pause_max = 20.0
	await _behind_one(t, at, behind)
	CivilianTuning.pause_chance = was[0]
	CivilianTuning.pause_min = was[1]
	CivilianTuning.pause_max = was[2]


func _behind_one(t: TestContext, at: Transform2D, behind: Node2D) -> void:
	var ground := Ground.of(
		at,
		[Vector2(-130, 0), Vector2(30, 0), Vector2(130, 0)],
		[0, 0, 0],
		[[0, 1], [1, 2]],
	)
	var ahead := Ground.put(t, &"ahead", ground, at * Vector2(-60, -17), 3)
	t.controller(&"ahead", &"head_for").head_for(0, 1)
	await t.seconds(1.0)
	behind.global_position = ahead.global_position - at.x * 40.0
	t.check(ahead.movement.velocity.length() > 5.0, "premise: the one ahead walks")
	var walking := _look(behind, at.x)
	t.check(not walking.queued(), "not queued behind one walking")
	var stopped := func() -> bool: return ahead.movement.velocity.length() < 1.0
	t.check(await t.until(stopped, 8.0), "premise: it pauses at the node")
	behind.global_position = ahead.global_position - at.x * 40.0
	t.check(_look(behind, at.x).queued(), "queued behind one pausing")


## The steering of `character` after one look, walking `want` with no room to pass.
func _look(character: Node2D, want: Vector2) -> RefCounted:
	var steer := Steer.new()
	var step: Vector2 = steer.round_others(character, want, Narrow.new())
	assert(step == Vector2.ZERO)
	return steer


## A lane with no room either side.
class Narrow:
	extends RefCounted

	func is_clear_at(_point: Vector2) -> bool:
		return false

	func along() -> Vector2:
		return Vector2.RIGHT
