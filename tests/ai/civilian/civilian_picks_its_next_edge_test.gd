extends GameTest
## #270, docs/civilians.md: at a node a civilian takes another edge at random: not the one it came
## by and not one something seals, and back the way it came when there is no other. Walked on a
## ground of the test's own: a cross of four edges with the southern one sealed.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const MIDDLE := Vector2(500, 500)
const ARM := 160.0
## The cross's nodes after the middle one (0), by the way they lie from it.
const ENDS := [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]
const FROM_WEST := 1
const NORTH := 2
const EAST := 3
const SOUTH := 4
const TRIES := 12


func describe() -> Dictionary:
	return {
		"name": "A civilian picks another open edge at a node",
		"description": "A civilian sent into the middle of a cross whose south edge is sealed "
			+ "takes north or east each time, never back, and turns back where that is all.",
		"tags": ["ai", "civilian", "walkway"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 1000))
	s.actor(&"civ", &"civilian", Vector2(100, 100))


func run(t: TestContext) -> void:
	var taken := {}
	for i in TRIES:
		var took := await _try(t, _cross(), i)
		taken[took] = taken.get(took, 0) + 1
	t.check(not taken.has(0), "it left the node every time (%s)" % taken)
	t.check(not taken.has(FROM_WEST), "never back the way it came (%s)" % taken)
	t.check(not taken.has(SOUTH), "never the sealed edge (%s)" % taken)
	t.check(taken.has(NORTH) and taken.has(EAST), "both open edges are taken (%s)" % taken)
	var dead_end := _cross()
	dead_end.neighbours.assign([[FROM_WEST, SOUTH], [0], [], [], [0]])
	var back := await _try(t, dead_end, 0)
	t.check(back == FROM_WEST, "with only a sealed edge ahead it goes back (%d)" % back)


## The cross, its southern edge shut by something right across it.
func _cross() -> CivilianGround:
	var nodes: Array = [MIDDLE]
	for way: Vector2 in ENDS:
		nodes.append(MIDDLE + way * ARM)
	var ground := Ground.graph(
		nodes, [[FROM_WEST, NORTH, EAST, SOUTH], [0], [0], [0], [0]], [0, 0, 0, 0, 0],
	)
	ground.solids.assign([Rect2(MIDDLE + Vector2(-60, 70), Vector2(120, 20))])
	return ground


## Walk `ground` from the west into the middle with seed `walk_seed`; the node it goes on toward,
## or 0 if it never leaves the middle.
func _try(t: TestContext, ground: CivilianGround, walk_seed: int) -> int:
	var civ := t.actor(&"civ")
	var walker: Node = t.controller(&"civ", &"walk_on")
	walker.walk_on(ground, walk_seed)
	civ.global_position = MIDDLE + Vector2.LEFT * 70.0
	walker.head_for(FROM_WEST, 0)
	var there := func() -> bool: return civ.global_position.distance_to(MIDDLE) < 6.0
	if not await t.until(there, 5.0):
		return 0
	var gone := func() -> bool: return civ.global_position.distance_to(MIDDLE) > 60.0
	if not await t.until(gone, 8.0):
		return 0
	var out: Vector2 = civ.global_position - MIDDLE
	var best := 0
	for i in ENDS.size():
		if best == 0 or out.dot(ENDS[i]) > out.dot(ENDS[best - 1]):
			best = i + 1
	return best
