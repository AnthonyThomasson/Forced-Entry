extends GameTest
## #343, docs/civilians.md CV3, CV5: the way round a bin, back to the walkway, goes neither over a
## parking lot's floor nor into a tower. Six civilians, each with a bin on its way and, on one
## side of the bin or the other, a lot or a tower: each goes by the other side. The fifth starts up
## against its tower's wall. The last has its bin on the point it heads for, and a lot that the
## straight way to the walkway just past the bin would cross on that side.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## Each case's walkway runs along this line, its own stretch `APART` px from the next's.
const LINE := 450.0
const APART := 800.0
## Of each case: the bin, and the lot or the tower beside it, in the case's own stretch.
const CASES: Array[Dictionary] = [
	{ "bin": Vector2(390, 300), "lot": Rect2(410, 220, 160, 170) },
	{ "bin": Vector2(410, 300), "lot": Rect2(230, 220, 160, 170) },
	{ "bin": Vector2(390, 300), "tower": Rect2(412, 220, 160, 170) },
	{ "bin": Vector2(410, 300), "tower": Rect2(228, 220, 160, 170) },
	{ "bin": Vector2(390, 330), "tower": Rect2(405, 100, 160, 270), "up_against": true },
	{ "bin": Vector2(400, LINE), "lot": Rect2(250, 300, 140, 120) },
]
## Where each civilian starts, in its case's stretch.
const START := Vector2(400, 150)
## A tower's wall and footprint margin, round its rooms.
const WALL := 11.0
## It is on the walkway again this near (px) the line (the spec's `stray`).
const ON_FOOT := 38.0
## A bin that has moved this far (px) was walked into.
const MOVED := 0.5
const SECONDS := 20.0


func describe() -> Dictionary:
	return {
		"name": "A civilian goes round a bin off the parking lot and the tower beside it",
		"description": "Walking back to the walkway with a bin on the way and a lot or a tower "
			+ "beside it, a civilian passes on the clear side.",
		"tags": ["ai", "civilian", "walkway", "parking"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, APART * CASES.size(), 600))
	for k in CASES.size():
		var at := Vector2(APART * k, 0)
		s.object(StringName("bin%d" % k), "street_bin", at + CASES[k]["bin"])
		s.actor(StringName("civ%d" % k), &"civilian", at + START)


func run(t: TestContext) -> void:
	var civs: Array = []
	var bins: Array = []
	var shut: Array[Rect2] = []
	for k in CASES.size():
		bins.append(t.object(StringName("bin%d" % k)))
		civs.append(_put(t, k, bins[k], shut))
	var stood: Array = bins.map(func(bin: Node2D) -> Vector2: return bin.global_position)
	var entered := {}
	var back := {}
	var until := t.time + SECONDS
	while t.time < until:
		await t.frames(3)
		_look(civs, shut, entered, back)
	t.expect_eq(back.size(), CASES.size(), "every one of them gets back to the walkway")
	t.check(entered.is_empty(), "none goes into its lot or tower: %s" % [entered])
	for k in CASES.size():
		var moved: float = (bins[k] as Node2D).global_position.distance_to(stood[k])
		t.check(moved < MOVED, "bin %d is not walked into (moved %.1f px)" % [k, moved])


## Set case `k`'s civilian walking over its ground, `bin` on it, and add to `shut` the rect it is
## to keep out of.
func _put(t: TestContext, k: int, bin: Node2D, shut: Array[Rect2]) -> Node2D:
	var at := Vector2(APART * k, 0)
	var ground := Ground.graph(
		[at + Vector2(60, LINE), at + Vector2(740, LINE)], [[1], [0]], [0, 0],
	)
	ground.solids.assign(Ground.footprints(t, [bin]))
	var rect: Rect2 = CASES[k].get("lot", CASES[k].get("tower", Rect2()))
	rect.position += at
	if CASES[k].has("lot"):
		ground.lots.append(rect)
		shut.append(rect)
	else:
		ground.buildings.append(rect)
		ground.solids.append(rect.grow(WALL))
		shut.append(rect if CASES[k].has("up_against") else rect.grow(WALL))
	return Ground.put(t, StringName("civ%d" % k), ground, at + START, 1)


## Note in `entered` each of `civs` in its rect of `shut`, and in `back` each on the walkway.
func _look(civs: Array, shut: Array[Rect2], entered: Dictionary, back: Dictionary) -> void:
	for k in civs.size():
		var p: Vector2 = civs[k].global_position
		if shut[k].has_point(p):
			entered[k] = p.round()
		if absf(p.y - LINE) <= ON_FOOT:
			back[k] = true
