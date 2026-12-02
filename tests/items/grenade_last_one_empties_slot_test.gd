extends GameTest
## G1: a grenade slot is a count. Selecting a slot the character does not carry does nothing;
## throwing the last grenade empties the slot and the character is holding its gun again (else its
## fists). Grenades are not guns: while one is held, `inventory.gun_slot()` is still the pistol,
## `ammo.rounds()` reads no ammo and reload does nothing.

const Probe := preload("res://tests/_ai/grenade_probe.gd")
const AIM := Vector2(500, 200)


func describe() -> Dictionary:
	return {
		"name": "The last grenade empties its slot",
		"description": "Slot 7 is not carried and selecting it does nothing; a gunman with one "
			+ "frag grenade throws it and holds the pistol again; a gunless one holds its fists. "
			+ "While held the grenade is not the gun.",
		"tags": ["grenade", "slot", "item"],
		"timeout": 12.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 600))
	s.actor(&"gunman", &"puppet", Vector2(150, 200), { "health:maximum": 100_000.0 })
	# One grenade and no gun: `start_rounds` is what `ItemRegistry.inventory_for` hands a new item
	# (its count for a grenade).
	s.actor(
		&"bare",
		&"puppet",
		Vector2(150, 450),
		{ "health:maximum": 100_000.0, "inventory:start_rounds": 1 },
	)


func run(t: TestContext) -> void:
	var gunman := t.actor(&"gunman")
	Probe.arm(gunman, 0, 1)
	if not t.require(
			Probe.count(gunman, Probe.FRAG) == 1,
			"the gunman carries one frag grenade (Character.inventory.item_count(8) = %d)"
				% Probe.count(gunman, Probe.FRAG),
	):
		return
	await _check_uncarried_slot(t, gunman)
	await _check_grenade_held(t, gunman)
	if not await _check_last_throw(t, gunman):
		return
	await _check_gunless(t)


## Selecting slot 7, which `gunman` does not carry, leaves it holding its pistol.
func _check_uncarried_slot(t: TestContext, gunman: Node) -> void:
	t.expect_eq(gunman.inventory.current_slot(), Probe.PISTOL, "it starts holding the pistol")
	t.puppet(&"gunman").select_slot(Probe.STUN)
	await t.frames(4)
	t.expect_eq(
		gunman.inventory.current_slot(),
		Probe.PISTOL,
		"selecting slot 7, which it does not carry, does nothing",
	)
	t.expect_eq(Probe.count(gunman, Probe.STUN), 0, "no stun grenades are carried")


## `gunman` holds its frag: not a gun, so its gun is still the pistol, no ammo, no reload.
func _check_grenade_held(t: TestContext, gunman: Node) -> void:
	await Probe.ready(t, &"gunman", Probe.FRAG, AIM)
	t.expect_eq(gunman.inventory.current_slot(), Probe.FRAG, "slot 8 is held")
	t.expect_eq(
		gunman.inventory.gun_slot(),
		Probe.PISTOL,
		"a grenade is not a gun: the gun it fights with is still the pistol",
	)
	t.expect_eq(gunman.weapon.ammo.rounds(), -1, "the held grenade has no ammo")
	t.expect_eq(gunman.weapon.ammo.rounds(Probe.PISTOL), 12, "the pistol keeps its magazine")
	t.puppet(&"gunman").reload()
	await t.frames(4)
	t.check(not gunman.weapon.ammo.is_reloading(), "reload does nothing with a grenade in the hand")


## `gunman` throws its last frag: the slot is emptied and it holds its pistol again. Whether it
## threw (false after a failed `require`).
func _check_last_throw(t: TestContext, gunman: Node) -> bool:
	t.puppet(&"gunman").shoot()
	if not t.require(
			await t.until(func(): return t.happened(&"throw"), 1.5),
			"the click throws it",
	):
		return false
	await t.frames(6)
	t.expect_eq(Probe.count(gunman, Probe.FRAG), 0, "the slot is empty after the last throw")
	t.check(not gunman.inventory.has_item(Probe.FRAG), "slot 8 is no longer carried")
	t.expect_eq(
		gunman.inventory.current_slot(),
		Probe.PISTOL,
		"the gunman is holding its pistol again",
	)
	t.expect_eq(
		gunman.inventory.current_item().gun_id(),
		&"pistol",
		"and the pistol is the item in its hand",
	)
	t.puppet(&"gunman").select_slot(Probe.FRAG)
	await t.frames(4)
	t.expect_eq(
		gunman.inventory.current_slot(),
		Probe.PISTOL,
		"an emptied slot cannot be selected again",
	)
	return true


## No gun at all: the gunless one throws its single frag and goes back to its fists.
func _check_gunless(t: TestContext) -> void:
	var bare := t.actor(&"bare")
	var kit := CharacterKit.new()
	kit.slots = [ItemRegistry.UNARMED_SLOT, ItemRegistry.FISTS_SLOT, Probe.FRAG]
	kit.hold_slot = Probe.FRAG
	bare.inventory.set_loadout(kit)
	t.puppet(&"bare").aim_at(Vector2(500, 450))
	await t.seconds(0.4)
	if not t.require(
			Probe.count(bare, Probe.FRAG) == 1 and bare.inventory.current_slot() == Probe.FRAG,
			"the gunless one holds its single frag grenade",
	):
		return
	t.puppet(&"bare").shoot()
	await t.seconds(0.8)
	t.expect_eq(Probe.count(bare, Probe.FRAG), 0, "its grenade is spent")
	t.expect_eq(
		bare.inventory.current_slot(),
		ItemRegistry.FISTS_SLOT,
		"with no gun it goes back to its fists",
	)
