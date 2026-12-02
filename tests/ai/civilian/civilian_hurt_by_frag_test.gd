extends GameTest
## #270, docs/civilians.md CV16: a frag's blast hurts and kills civilians as it does anyone. A
## puppet throws a frag between a civilian 80 px from it, which dies, and one 200 px from it,
## which is hurt.

const Probe := preload("res://tests/_ai/grenade_probe.gd")
const FROM := Vector2(100, 450)
const AIM := Vector2(500, 450)


func describe() -> Dictionary:
	return {
		"name": "A frag blast hurts and kills civilians",
		"description": "A frag lands by two civilians: the near one dies of the blast, the "
			+ "further one is hurt by it.",
		"tags": ["ai", "civilian", "grenade", "frag", "blast", "damage"],
		"timeout": 14.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 1000))
	s.switch(&"nav.rebake", false)
	s.actor(&"thrower", &"puppet", FROM, { "health:maximum": 100_000.0 })
	s.actor(&"near", &"civilian", AIM + Vector2(0, -80))
	s.actor(&"further", &"civilian", AIM + Vector2(0, 200))


func run(t: TestContext) -> void:
	var thrower := t.actor(&"thrower")
	Probe.arm(thrower, 0, 1)
	if not t.require(Probe.count(thrower, Probe.FRAG) == 1, "premise: a frag carried"):
		return
	await Probe.throw_at(t, &"thrower", Probe.FRAG, AIM)
	if not t.require(await Probe.wait_boom(t, &"frag", 6.0), "premise: the frag goes off"):
		return
	await t.seconds(0.3)
	var near := t.actor(&"near")
	t.check(not Probe.blast_hits(t, near).is_empty(), "the near civilian takes the blast")
	t.check(near.health.is_dead, "and dies (health %.0f)" % near.health.current)
	var further := t.actor(&"further")
	t.check(not Probe.blast_hits(t, further).is_empty(), "the further one takes the blast too")
	t.check(
		further.health.current < further.health.maximum,
		"and is hurt (%.0f / %.0f)" % [further.health.current, further.health.maximum],
	)
