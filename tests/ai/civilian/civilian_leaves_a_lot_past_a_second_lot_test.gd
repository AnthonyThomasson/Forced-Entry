extends GameTest
## #296, docs/civilians.md CV5: a civilian put on a parking lot's floor walks out of it, but never
## by a way that runs on into a second lot: that is a lot to cross, and the nearest edge it does
## not cross one to is taken instead.

## The block's ring, a square a civilian walks round.
const SIDE := 1000.0
## Where it stands: on the first lot, the top edge nearest (200 px) with a second lot between.
const AT := Vector2(500, 200)
const FIRST := Rect2(450, 150, 100, 100)
const SECOND := Rect2(450, 50, 100, 100)
## It has reached the ring when it is this near (px) an edge.
const AT_RING := 40.0
const SECONDS := 40.0


func describe() -> Dictionary:
	return {
		"name": "A civilian on a lot does not walk out across a second lot",
		"description": "Put on a parking lot's floor with a second lot between it and the nearest "
			+ "ring edge, it takes another edge and never sets foot on the second lot.",
		"tags": ["ai", "civilian", "walkway", "parking"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(-200, -200, SIDE + 400, SIDE + 400))
	s.actor(&"civ", &"civilian", Vector2(100, 100))


func run(t: TestContext) -> void:
	var nodes := PackedVector2Array(
		[Vector2.ZERO, Vector2(SIDE, 0), Vector2(SIDE, SIDE), Vector2(0, SIDE)],
	)
	var ground := {
		"nodes": nodes, "neighbours": [[1, 3], [0, 2], [1, 3], [2, 0]],
		"blocks": PackedInt32Array([0, 0, 0, 0]), "buildings": [], "lots": [FIRST, SECOND],
		"solids": [],
	}
	var civ: Node2D = t.actor(&"civ")
	t.controller(&"civ", &"walk_on").walk_on(ground, 1)
	civ.global_position = AT
	if not t.require(FIRST.has_point(AT), "premise: it stands on the first lot"):
		return
	var seen := { "on_second": false }
	var at_ring := func() -> bool:
		var p := civ.global_position
		seen["on_second"] = seen["on_second"] or SECOND.has_point(p)
		return minf(p.x, SIDE - p.x) < AT_RING or p.y > SIDE - AT_RING
	t.check(
		await t.until(at_ring, SECONDS),
		"it walks out to the ring (at %s)" % civ.global_position.round(),
	)
	t.check(not seen["on_second"], "it never sets foot on the second lot")
