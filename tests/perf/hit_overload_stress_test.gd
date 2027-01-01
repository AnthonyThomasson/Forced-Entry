extends GameTest
## Performance guard: hundreds of hits land on one chair and one character. Debris and blood each
## have a cap (the Despawner, the per-body splatter cap); the caps hold and frame cost stays within
## budget while the hits land.
## Where main-thread instructions are counted the frames are judged on them, and on the ms
## only in a quiet run (`perf-instructions.md`).

const Perf := preload("res://tests/_perf/perf_probe.gd")
const HITS_PER_FRAME := 4
const FRAMES := 150
# Frame budgets are the smooth-match standard (Perf.SMOOTH_*). The pool limit is a count, so it is
# tight.
# BloodSplatConfig.max_splats_per_body, plus slack for ones not yet freed.
const BLOOD_SPLAT_LIMIT := 80


func describe() -> Dictionary:
	return {
		"name": "Hundreds of hits keep debris and blood capped",
		"description": "600 hits land on a chair and 600 on a sturdy character; tracked debris and "
			+ "blood splatters stay capped and frame cost stays within budget.",
		"tags": ["deformation", "debris", "blood"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 400))
	s.switch(&"physics.blood", true)
	s.switch(&"physics.debris", true)
	s.switch(&"nav.rebake", false)
	s.object(&"chair", "chair", Vector2(200, 200))
	s.actor(&"victim", &"puppet", Vector2(500, 200), { "health:maximum": 1_000_000.0 })


func _hit(at: Vector2, i: int, source: Node) -> HitInfo:
	var hit := HitInfo.new()
	hit.position = at + Vector2.from_angle(i * 0.9) * 10.0
	hit.normal = Vector2.from_angle(i * 0.9)
	hit.direction = -hit.normal
	hit.damage = 25.0
	hit.source = source
	return hit


func run(t: TestContext) -> void:
	var chair := t.object(&"chair")
	var victim := t.actor(&"victim")
	await t.frames(2)

	var land := func(frame: int):
		for k in HITS_PER_FRAME:
			var i := frame * HITS_PER_FRAME + k
			chair.take_hit(_hit(chair.global_position, i, null))
			victim.health.take_hit(_hit(victim.global_position, i, null))
	var stats := await Perf.frame_stats(t, FRAMES, land)
	Perf.within_frames(t, "hit overload", stats)

	t.check(
		Despawner.count() <= Despawner.max_scene_objects,
		"the Despawner cap holds (%d tracked)" % Despawner.count(),
	)
	var live := t.world.find_children("BloodSplat*", "Node2D", true, false).size()
	GameLog.say("PERF hit overload live blood splats %d" % live)
	t.trace("live blood splats", live)
	t.check(
		live <= BLOOD_SPLAT_LIMIT,
		"live blood splats: %d, limit %d" % [live, BLOOD_SPLAT_LIMIT],
	)
	t.check(not victim.health.is_dead, "the victim survived the hits")
