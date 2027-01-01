extends GameTest
## #343, docs/civilians.md CV3, CV4: going round a bin on its way back to the walkway, a civilian
## that bends round someone standing there does not bend into the bin. Four civilians, each with a
## bin on its way and one standing where the way round it goes.

const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## Each case's walkway runs along this line, its own stretch `APART` px from the next's.
const LINE := 450.0
const APART := 800.0
## Of each case, in its own stretch: where the civilian starts, the bin, and where one stands.
const START := Vector2(400, 150)
const BIN := Vector2(395, 300)
const STANDING: Array[Vector2] = [
	Vector2(421, 285), Vector2(421, 300), Vector2(429, 285), Vector2(429, 300),
]
## It is on the walkway again this near (px) the line (the spec's `stray`).
const ON_FOOT := 38.0
## A bin that has moved this far (px) was walked into.
const MOVED := 0.5
## A walker this near (px) its one standing has met them: two bodies touch at 28.
const NEAR := 40.0
const SECONDS := 30.0


func describe() -> Dictionary:
	return {
		"name": "A civilian passes one standing by a bin without walking into the bin",
		"description": "Walking back to the walkway round a bin, a civilian meets someone "
			+ "standing by it: it gets past and the bin does not move.",
		"tags": ["ai", "civilian", "walkway"],
		"timeout": 50.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, APART * STANDING.size(), 600))
	for k in STANDING.size():
		var at := Vector2(APART * k, 0)
		s.object(StringName("bin%d" % k), "street_bin", at + BIN)
		s.actor(StringName("civ%d" % k), &"civilian", at + START)
		s.actor(StringName("other%d" % k), &"puppet", at + STANDING[k])


func run(t: TestContext) -> void:
	var civs: Array = []
	var bins: Array = []
	for k in STANDING.size():
		var at := Vector2(APART * k, 0)
		bins.append(t.object(StringName("bin%d" % k)))
		var ground := Ground.graph(
			[at + Vector2(60, LINE), at + Vector2(740, LINE)], [[1], [0]], [0, 0],
		)
		ground.solids.assign(Ground.footprints(t, [bins[k]]))
		civs.append(Ground.put(t, StringName("civ%d" % k), ground, at + START, 1))
	# One standing up against a bin nudges it as it appears; the walker is still far off.
	await t.frames(6)
	var stood: Array = bins.map(func(bin: Node2D) -> Vector2: return bin.global_position)
	var back := {}
	var met := {}
	var until := t.time + SECONDS
	while t.time < until:
		await t.frames(3)
		for k in civs.size():
			var other := t.actor(StringName("other%d" % k))
			if civs[k].global_position.distance_to(other.global_position) <= NEAR:
				met[k] = true
			if absf(civs[k].global_position.y - LINE) <= ON_FOOT:
				back[k] = true
	if not t.require(met.size() == STANDING.size(), "premise: each walker meets its one standing"):
		return
	t.expect_eq(back.size(), STANDING.size(), "every one of them gets back to the walkway")
	for k in STANDING.size():
		var moved: float = (bins[k] as Node2D).global_position.distance_to(stood[k])
		t.check(moved < MOVED, "bin %d is not walked into (moved %.1f px)" % [k, moved])
