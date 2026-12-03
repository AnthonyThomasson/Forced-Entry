extends GameTest
## (A level round at a head flies over a chair, so the piece behind is a wardrobe.) A round that
## passes through a character carries its blood on: a wardrobe standing within
## `BallisticsPenetrationConfig.blood_carry_distance` behind the target bursts blood droplets where
## the round hits it.

const FxTap := preload("res://tests/_physics/fx_tap.gd")
## The red of the droplets a blood burst throws.
const BLOOD := Color(0.6, 0.05, 0.06)
## The wardrobe's near face, and how far round it a burst counts as its own (the target stands
## farther off).
const FACE := Vector2(415, 200)
const NEAR := 50.0


func describe() -> Dictionary:
	return {
		"name": "A round carries blood onto what is behind its target",
		"description": "A puppet shoots through another; the wardrobe just behind bursts blood "
			+ "droplets where the round hits it.",
		"tags": ["hit particles", "blood", "penetration", "pistol"],
		"timeout": 6.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 400))
	s.switch(&"physics.blood", true)
	s.switch(&"physics.hit_particles", true)
	s.set_static(BallisticsPenetrationConfig, "blood_carry_distance", 400.0)
	s.actor(&"shooter", &"puppet", Vector2(100, 200), { "start_slot": 3 })
	s.actor(&"target", &"puppet", Vector2(300, 200), { "health:maximum": 400.0 })
	s.object(&"wardrobe", "wardrobe", Vector2(460, 200))


func run(t: TestContext) -> void:
	var tap := FxTap.new().attach()
	var shooter := t.puppet(&"shooter")
	shooter.aim_at(t.actor(&"target"))
	await t.seconds(0.5)
	shooter.shoot()
	var wardrobe := t.object(&"wardrobe")
	var struck := func(d: Dictionary) -> bool: return d["victim"] == wardrobe
	var reached: bool = await t.until(func(): return t.happened(&"hit", struck), 2.0)
	await t.frames(2)
	tap.detach()
	if not t.require(reached, "the round reaches the wardrobe"):
		return
	var there: Array[Dictionary] = tap.bursts_near(FACE, NEAR)
	if not t.require(not there.is_empty(), "premise: the wardrobe's hit burst"):
		return
	t.check(
		there.any(func(b): return b["color"].is_equal_approx(BLOOD)),
		"blood droplets burst off the wardrobe",
	)
