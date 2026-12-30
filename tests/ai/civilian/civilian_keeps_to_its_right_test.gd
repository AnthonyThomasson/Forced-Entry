extends GameTest
## #270, docs/civilians.md: which side of an edge's line a civilian walks: along a sidewalk its own
## right of the line, whichever way it goes; over a road its own side of the crossing strip's
## middle, which lies off the line, out from the corner. So two walking opposite ways are apart.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## How far (px) a way lies to the walker's right of a sidewalk's line: half of `apart`.
const RIGHT := 17.0
## The middle of a crossing's strip, px out from the line, away from the sidewalks' side: half of
## what `crossing_off` allows toward the junction (38) over what it allows toward the block (15).
const MIDDLE := 11.5
const SLACK := 3.0


func describe() -> Dictionary:
	return {
		"name": "A civilian keeps to its right of the way",
		"description": "Both ways along a sidewalk a civilian walks right of the line; both ways "
			+ "over a road it walks its own side of the crossing strip's middle.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	var spots := [Vector2(-130, 0), Vector2(130, 0), Vector2(-130, 90), Vector2(130, 90)]
	var sidewalk := Ground.of(at, spots, [0, 0, 0, 0], [[0, 1]])
	# Heading +x its right is +y, heading -x it is -y.
	var out := await _across(t, at, sidewalk, [0, 1])
	var home := await _across(t, at, sidewalk, [1, 0])
	t.check(absf(out - RIGHT) < SLACK, "going one way it keeps right (y %.1f)" % out)
	t.check(absf(home + RIGHT) < SLACK, "and going the other (y %.1f)" % home)
	# The same line as a way over a road: each end's own sidewalk goes on toward +y.
	var crossing := Ground.of(at, spots, [0, 1, 0, 1], [[0, 1], [0, 2], [1, 3]])
	out = await _across(t, at, crossing, [0, 1])
	home = await _across(t, at, crossing, [1, 0])
	t.check(out > home + 30.0, "the two ways over lie apart (y %.1f and %.1f)" % [out, home])
	t.check(
		absf((out + home) * 0.5 + MIDDLE) < SLACK,
		"either side of the strip's middle (y %.1f and %.1f)" % [out, home],
	)


## How far across the line the civilian is halfway along `ground`, walking from the node `ends[0]`
## to `ends[1]`.
func _across(t: TestContext, at: Transform2D, ground: CivilianGround, ends: Array) -> float:
	var from: Vector2 = ground.nodes[ends[0]]
	var civ := Ground.put(t, &"civ", ground, from, 5)
	t.controller(&"civ", &"head_for").head_for(ends[0], ends[1])
	var start := signf(Ground.local(at, civ).x)
	var halfway := func() -> bool: return Ground.local(at, civ).x * start <= 0.0
	t.check(await t.until(halfway, 8.0), "it gets halfway (at %s)" % Ground.local(at, civ))
	return Ground.local(at, civ).y
