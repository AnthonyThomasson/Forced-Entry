extends GameTest
## A pistol shot that strikes a chair counts its damage and darkens it (the hittable contract,
## #279): the `hit` event names the chair, its `Deformable.damage_total` rises and the 3D rig tints
## it darker, a second round darker still.

## A round aimed this low (px) meets a chair, a lamp or a car; a level one at the muzzle flies over.
const LOW := 10.0
## Interface 4's darkening: the tint goes this share of the way to black at most, at this much
## damage, and in proportion below it.
const DARKEN_MAX := 0.35
const DARKEN_FULL := 100.0


func describe() -> Dictionary:
	return {
		"name": "A shot darkens a chair",
		"description": "A puppet shoots a chair across an arena twice: each hit raises the chair's "
			+ "damage and darkens its tint.",
		"tags": ["deformation", "hittable", "pistol", "chair", "mirror"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 400))
	s.switch(&"nav.rebake", false)
	s.actor(&"shooter", &"puppet", Vector2(120, 200), { "start_slot": 3 })
	s.object(&"chair", "chair", Vector2(500, 200))


func run(t: TestContext) -> void:
	var mirror := MeshCarrier.new()
	ObjectMeshes.register(mirror.builders)
	t.world.add_child(mirror)
	mirror.carry(t.world)
	var chair := t.object(&"chair")
	await t.until(func() -> bool: return mirror.mesh_of(chair) != null, 2.0)
	var rig := mirror.mesh_of(chair) as FurnitureRig
	if not t.require(rig != null, "premise: the chair has a rig"):
		return
	var deformable: Deformable = chair.physics.deformable
	if not t.require(
			deformable.damage_total == 0.0 and rig.tint() == Color.WHITE,
			"premise: an unhurt chair is untinted",
	):
		return

	var first := await _shoot(t, chair, deformable)
	t.check(first > 0.0, "the round raised the chair's damage (%.1f)" % first)
	_check_tint(t, mirror.mesh_of(chair) as FurnitureRig, first, "after one round")
	var second := await _shoot(t, chair, deformable)
	t.check(second > first, "a second round raised it again (%.1f)" % second)
	_check_tint(t, mirror.mesh_of(chair) as FurnitureRig, second, "after two rounds")


## Shoot the chair where it stands now and wait for the hit; its damage then.
func _shoot(t: TestContext, chair: Node2D, deformable: Deformable) -> float:
	var struck := func(d: Dictionary) -> bool: return d["victim"] == chair
	var before := t.events_of(&"hit", struck).size()
	var shooter := t.puppet(&"shooter")
	shooter.aim_at(chair.global_position, LOW)
	await t.seconds(0.5)
	shooter.shoot()
	t.check(
		await t.until(func() -> bool: return t.events_of(&"hit", struck).size() > before, 2.0),
		"a hit event names the chair",
	)
	await t.frames(2)
	return deformable.damage_total


## The rig's tint is the grey that `damage` darkens white to.
func _check_tint(t: TestContext, rig: FurnitureRig, damage: float, when: String) -> void:
	var tint := rig.tint()
	var shade := 1.0 - DARKEN_MAX * minf(damage / DARKEN_FULL, 1.0)
	t.expect_near(tint.r, shade, 0.001, "%s: the tint is darkened by the damage" % when)
	t.check(tint.r == tint.g and tint.g == tint.b, "%s: evenly (%s)" % [when, tint])
