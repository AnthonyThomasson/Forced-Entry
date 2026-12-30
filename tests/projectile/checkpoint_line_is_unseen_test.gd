extends GameTest
## Ticket #344 rule 7: the unseen line is only for legs and wheels. A round fired across it strikes
## who stands beyond, sight reaches them, and a lobbed grenade lands past it.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Grenades := preload("res://tests/_ai/grenade_probe.gd")
const SHOOTER := Vector2(75, -90)
## A civilian standing on the line's far half, short of the shut arm.
const BEYOND := Vector2(75, -268)
const LOB := Vector2(0, -430)


func describe() -> Dictionary:
	return {
		"name": "Rounds, sight and grenades pass the unseen line",
		"description": "Across the checkpoint's unseen line a round wounds a civilian, sight "
			+ "reaches them and a frag lands on the far side.",
		"tags": ["checkpoint", "projectile", "line", "bullet", "grenade"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.actor(&"shooter", &"puppet", Maps.at(SHOOTER.x, SHOOTER.y),
			{ "faction": Factions.INVADER, "health:maximum": 1000.0 })
	s.actor(&"beyond", &"puppet", Maps.at(BEYOND.x, BEYOND.y),
			{ "faction": Factions.CIVILIAN, "health:maximum": 1000.0 })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var shooter := t.actor(&"shooter") as Node2D
	var target := t.actor(&"beyond") as Node2D
	var space := TwinSpace.space_of(shooter)
	var seen := SightRay.sees(
		space, SightRay.eye_point(shooter), target.global_position,
		SightRay.target_heights(target), SightRay.exclude_of(target),
	)
	t.check(seen, "sight reaches across the line")

	Grenades.arm(shooter, 0, 1)
	t.puppet(&"shooter").select_slot(3)
	var health: float = target.health.current
	t.puppet(&"shooter").aim_at(target)
	await t.seconds(0.6)
	t.puppet(&"shooter").shoot()
	await t.seconds(0.5)
	t.check(target.health.current < health, "a round crosses the line and wounds")

	await Grenades.throw_at(t, &"shooter", Grenades.FRAG, Maps.at(LOB.x, LOB.y))
	if not t.require(await Grenades.wait_boom(t, &"frag", 6.0), "the frag goes off"):
		return
	var boom: Vector2 = Grenades.booms(t, &"frag")[0]["data"]["position"]
	var y := (Maps.frame().affine_inverse() * boom).y
	t.check(y < -300.0, "the frag went off past the line (y %.0f)" % y)
	t.check(checkpoint.line != null, "with the line standing")
