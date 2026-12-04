extends GameTest
## G3, G7, G8: a grenade goes off with the numbers it was thrown with. The frag row is gutted (no
## blast, no fragments) while the grenade is in the air: its burst still reaches 250 px, hurts the
## body beside it with the full blast and throws its 40 fragments.

const Probe := preload("res://tests/_ai/grenade_probe.gd")
const FROM := Vector2(100, 450)
const AIM := Vector2(500, 450)
## Slack on the blast's full damage: the burst point is the grenade's rest point, not the aim point.
const SLACK := 8.0


func describe() -> Dictionary:
	return {
		"name": "A grenade in the air keeps the numbers it was thrown with",
		"description": "A frag is thrown, and while it flies the frag's numbers are taken away: "
			+ "it still bursts with the full blast and its 40 fragments.",
		"tags": ["grenade", "frag", "blast", "fragments"],
		"timeout": 14.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 900))
	s.switch(&"nav.rebake", false)
	# a copy for this test to gut mid-flight; the rows are put back after it
	s.set_static(GrenadeConfig, &"grenades", GrenadeConfig.grenades.duplicate(true))
	s.actor(&"thrower", &"puppet", FROM, { "health:maximum": 100_000.0 })
	s.actor(&"near", &"puppet", AIM + Vector2(0, -80), { "health:maximum": 100_000.0 })


func run(t: TestContext) -> void:
	var thrower := t.actor(&"thrower")
	Probe.arm(thrower, 0, 1)
	await Probe.throw_at(t, &"thrower", Probe.FRAG, AIM)
	if not t.require(
			await t.until(func(): return not Probe.live(t).is_empty(), 1.0),
			"the frag is in the air",
	):
		return
	var row := GrenadeConfig.row(&"frag")
	row["blast_radius"] = 0.0
	row["blast_damage"] = 0.0
	row["fragments"] = 0
	var before := t.spawned("Projectile").size()
	if not t.require(await Probe.wait_boom(t, &"frag", 6.0), "the frag grenade goes off"):
		return
	await t.frames(3)
	t.expect_near(
		float(Probe.booms(t, &"frag")[0]["data"]["radius"]),
		Probe.BLAST_RADIUS,
		0.01,
		"the burst has the radius it was thrown with",
	)
	var hits := Probe.blast_hits(t, t.actor(&"near"))
	if t.require(not hits.is_empty(), "the body 80 px from it takes a blast hit"):
		t.check(
			float(hits[0]["data"]["damage"]) >= Probe.BLAST_DAMAGE - SLACK,
			"the full blast it was thrown with (%.0f)" % hits[0]["data"]["damage"],
		)
	t.expect_eq(t.spawned("Projectile").size() - before, 40, "and its 40 fragments")
