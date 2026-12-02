extends GameTest
## G17 (amended: "frag out, take cover"): a frag may be thrown at a hostile that lies inside the
## thrower's own danger zone when the thrower can get safe before the fuse is out. An invader with a
## frag stands 180 px from a hostile that is hidden behind a couch and a desk filling a hall, so the
## blast would reach it, but it is already at the near side of that cover, a few steps behind it:
## the cover shields a crouched body from the burst on the floor but a standing one is hit over its
## back (the 3D line from the floor rises to the head past the cover's top, G7). It throws, radios
## frag out, crouches and holds the crouch until the bang, and is unharmed by it; then it goes back
## to its gun. The whole pipeline runs, recorded Von at every level. A `require` that the AI took
## the GRENADE path comes first, so a different Von choice reads as a set-up finding.
##
## Premises: the hostile is a household *puppet* that cannot be killed and never shoots; the invader
## is armed with one frag here because the test world keeps the default inventory, the way Main arms
## a spawn.

const Hiding := preload("res://tests/_ai/hiding_piece.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
## The couch and desk (120 px wide) stand with their near edge (670) 15 px clear of the invader, as
## the hostile stands 180 px on, 45 px beyond their far edge (790): a body standing in the couch's
## edge would be shoved out of it by the physics, and the pair of pieces then part.
const INVADER_AT := Vector2(655, 56)
const HOSTILE_AT := Vector2(835, 56)
const COVER_X := 730.0


func describe() -> Dictionary:
	return {
		"name": "An invader frags a hostile inside its own zone and takes cover from it",
		"description": "A hostile hides behind a couch and a desk 180 px from an invader with a "
			+ "frag: it takes the GRENADE tactic, throws, crouches on its side of the cover until "
			+ "the bang, takes no blast, and is back on its gun afterwards.",
		"tags": ["ai", "grenade", "combat", "cover", "von"],
		"requires_von": true,
		# A frag shoves rigid furniture, and the engine settles touching bodies in the order of the
		# slots they were allocated in, which follows what the process ran before: the snapshot's
		# wording at a band edge then differs from the recording's. A fresh process plays it as it
		# was recorded.
		"own_process": true,
		"timeout": 100.0,
	}


func configure(s: TestSetup) -> void:
	Hiding.von_out(s)
	# A hall 100 px wide inside, wall to wall: a couch and a desk (44 px tall) across it leave no
	# line to the hostile and shield a crouched body.
	s.layout(
		[{ "key": "hall", "type": "hallway", "rect": Rect2(0, 0, 900, 112) }],
		[{ "pos": Vector2(0, 56), "width": 80.0 }],
	)
	s.object(&"sofa", Hiding.low_cover("sofa"), Vector2(COVER_X, 31))
	s.object(&"desk", Hiding.low_cover("desk"), Vector2(COVER_X, 81))
	s.actor(&"i", &"invader", INVADER_AT, { "facing": Vector2.RIGHT })
	# Standing, the hostile is seen and shot over the sofa; the run has it duck once it is seen, and
	# the invader then knows it behind cover it cannot shoot through (`docs/grenades.md` G17).
	GrenadeAi.hostile(s, &"h", HOSTILE_AT, INVADER_AT)


func run(t: TestContext) -> void:
	var inv := t.actor(&"i")
	Probe.arm(inv, 0, 1)
	if not await Hiding.duck_after_seen(t, &"h", &"i"):
		return
	if not t.require(
			Probe.count(inv, Probe.FRAG) == 1,
			"the invader carries a frag grenade (Character.inventory.item_count(8) = %d)"
				% Probe.count(inv, Probe.FRAG),
	):
		return
	var seen: Array = []
	if not t.require(
			await GrenadeAi.wait_act(t, &"i", "grenade", 60.0, seen),
			"the AI took the GRENADE tactic (its acts: %s)" % str(seen),
	):
		return
	if not t.require(
			await t.until(func(): return t.happened(&"throw"), 12.0),
			"the invader threw something (acting: %s)" % str(seen.back()),
	):
		return
	var thrown: Dictionary = Probe.raw(t, &"throw")[0]
	t.check(
		thrown["data"].get("attacker") == inv and thrown["data"].get("kind") == &"frag",
		"the invader threw its frag",
	)
	t.check(not GrenadeAi.callouts(t, &"frag_out", &"i").is_empty(), "and radioed frag out")
	var samples := await _posture_until_bang(t, inv, float(thrown["time"]))
	if not t.require(not Probe.booms(t, &"frag").is_empty(), "the frag went off"):
		return
	await _check_covered(t, inv, samples)


# From the throw to the bang: the posture the thrower holds.
func _posture_until_bang(t: TestContext, inv: Node, thrown_at: float) -> Array:
	var samples: Array = []
	while Probe.booms(t, &"frag").is_empty() and t.time < thrown_at + 6.0:
		samples.append({ "t": t.time, "posture": inv.posture.stance(), "p": inv.global_position })
		await t.frames(1)
	return samples


func _check_covered(t: TestContext, inv: Node, samples: Array) -> void:
	var boom: Dictionary = Probe.booms(t, &"frag")[0]
	var at: Vector2 = boom["data"]["position"]
	t.require(
		at.distance_to(inv.global_position) <= Probe.FRAG_ZONE,
		"set-up: the invader was inside the frag's %.0f px zone (%.0f px from where it went off)"
			% [Probe.FRAG_ZONE, at.distance_to(inv.global_position)],
	)
	var last: Array = samples.filter(func(s): return float(s["t"]) >= float(boom["time"]) - 1.0)
	t.check(
		not last.is_empty() and last.all(func(s): return s["posture"] == &"crouch"),
		"for the last second before the bang the invader was crouched (%s)"
			% str(last.map(func(s): return s["posture"]).slice(0, 3)),
	)
	t.check(
		GrenadeAi.shielded(t, at, inv),
		"behind the couch and desk, which shield a crouched body from the blast",
	)
	t.check(Probe.blast_hits(t, inv).is_empty(), "so the blast did not touch it")
	t.check(
		not inv.health.is_dead and inv.health.current >= inv.health.maximum - 0.01,
		"and it is unhurt (%.0f / %.0f)" % [inv.health.current, inv.health.maximum],
	)
	await t.seconds(1.5)
	t.expect_eq(inv.inventory.current_slot(), Probe.PISTOL, "after the bang it is back on its gun")
