extends GameTest
## Ticket #344 rule 7: the unseen line is only for legs and wheels. A round fired across it strikes
## who stands beyond, sight reaches them, a lobbed grenade lands past it and a body that falls into
## it lies across it.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Grenades := preload("res://tests/_ai/grenade_probe.gd")
const Casing := preload("res://scenes/projectile/casing.gd")
const Chip := preload("res://scenes/physics/debris.gd")
const CharacterRagdoll := preload("res://scenes/character/body/character_ragdoll.gd")
## Where a casing is let go, on the city's side, and how far it is thrown (past the line).
const CASING_FROM := Vector2(30, -200)
const CASING_THROW := 120.0
## How fast (px/s) a gun is let go toward the line.
const DROP_SPEED := 300.0
## A fighter on the city's side, up against the line.
const FALLING := Vector2(-150, -218)
const SHOOTER := Vector2(75, -90)
## A civilian standing on the line's far half, short of the shut arm.
const BEYOND := Vector2(75, -268)
const LOB := Vector2(0, -430)


func describe() -> Dictionary:
	return {
		"name": "Rounds, sight and small flying things pass the unseen line",
		"description": "Across the checkpoint's unseen line a round wounds a civilian, sight "
			+ "reaches them, and a frag, a casing, a chip and a dropped gun land on the far side.",
		"tags": ["checkpoint", "projectile", "line", "bullet", "grenade"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.set_static(CasingConfig, &"eject_distance", CASING_THROW)
	s.actor(&"shooter", &"puppet", Maps.at(SHOOTER.x, SHOOTER.y),
			{ "faction": Factions.INVADER, "health:maximum": 1000.0 })
	s.actor(&"beyond", &"puppet", Maps.at(BEYOND.x, BEYOND.y),
			{ "faction": Factions.CIVILIAN, "health:maximum": 1000.0 })
	s.actor(&"fallen", &"puppet", Maps.at(FALLING.x, FALLING.y), { "faction": Factions.INVADER })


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

	await _casing(t)
	await _chip(t)
	await _dropped(t)
	await _corpse(t)

	await Grenades.throw_at(t, &"shooter", Grenades.FRAG, Maps.at(LOB.x, LOB.y))
	if not t.require(await Grenades.wait_boom(t, &"frag", 6.0), "the frag goes off"):
		return
	var boom: Vector2 = Grenades.booms(t, &"frag")[0]["data"]["position"]
	var y := (Maps.frame().affine_inverse() * boom).y
	t.check(y < -300.0, "the frag went off past the line (y %.0f)" % y)
	t.check(checkpoint.line != null, "with the line standing")


## A fighter killed by a blow toward the line falls onto it, and lies with joints past its middle.
func _corpse(t: TestContext) -> void:
	var body := t.actor(&"fallen") as Node2D
	var hit := HitInfo.new()
	hit.position = body.global_position
	hit.direction = Maps.dir(0, -1)
	hit.normal = -hit.direction
	hit.damage = 1000.0
	hit.height = 45.0
	body.health.take_hit(hit)
	var ragdoll: CharacterRagdoll = body.anatomy.ragdoll
	if not t.require(await t.until(ragdoll.is_settled, 8.0), "the corpse comes to rest"):
		return
	var deepest := INF
	for i in ragdoll.body.point_count():
		var point := ragdoll.point(i)
		var at := body.global_position + Vector2(point.x, point.y)
		deepest = minf(deepest, (Maps.frame().affine_inverse() * at).y)
	t.check(deepest < -250.0, "the corpse lies across the line (to y %.0f)" % deepest)


## A casing thrown low, under the boom, comes to rest beyond the line.
func _casing(t: TestContext) -> void:
	var casing := Casing.new()
	t.world.house.add_child(casing)
	casing.global_position = Maps.at(CASING_FROM.x, CASING_FROM.y)
	casing.start(Maps.dir(0, -1), 20.0)
	await t.seconds(3.0)
	var y := (Maps.frame().affine_inverse() * casing.global_position).y
	t.check(y < -266.0, "the casing flew past the line (y %.0f)" % y)


## A chip of debris kicked low across the line flies past it (it goes once it has come to rest).
func _chip(t: TestContext) -> void:
	var chip := Chip.new()
	t.world.house.add_child(chip)
	chip.global_position = Maps.at(-60, CASING_FROM.y)
	chip.eject_distance = CASING_THROW
	chip.start(Maps.dir(0, -1), 20.0)
	var deepest := INF
	for i in 180:
		await t.frames(1)
		if not is_instance_valid(chip):
			break
		deepest = minf(deepest, (Maps.frame().affine_inverse() * chip.global_position).y)
	t.check(deepest < -266.0, "the chip flew past the line (y %.0f)" % deepest)


## A gun let go toward the line comes to rest beyond it.
func _dropped(t: TestContext) -> void:
	var from := Maps.at(-90, CASING_FROM.y)
	var gun := DroppedItem.spawn(ItemRegistry.create(6), 0.0, Maps.dir(0, -DROP_SPEED))
	gun.place(t.world.house, from, from)
	await t.seconds(3.0)
	var y := (Maps.frame().affine_inverse() * gun.global_position).y
	t.check(y < -266.0, "the dropped gun went past the line (y %.0f)" % y)
