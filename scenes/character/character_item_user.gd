class_name CharacterItemUser extends ItemUser
## The character as the items it holds see it (`character.gd`'s `item_user`, Items' `ItemUser`,
## interface 6): each call forwarded to the component that answers it. The character passes it to
## every item call that takes a user. It holds the character only, never an item.

## The character using the items.
var character: Node2D


## The item user `host` is.
func _init(host: Node2D) -> void:
	super(CharacterItemMagazines.new(host))
	character = host


## The character, or null once it is freed.
func body() -> Node2D:
	return character if is_instance_valid(character) else null


## Where it spawns into (`character.world_root`).
func world_root() -> Node:
	return character.world_root()


## Its `facing`.
func body_facing() -> Vector2:
	return character.facing


## `posture.pose()`.
func pose() -> StringName:
	return character.posture.pose()


## `health.is_dead`.
func is_dead() -> bool:
	return character.health.is_dead


## `inventory.current_item()`.
func held_item() -> Item:
	return character.inventory.current_item()


## Nothing once the character is freed (a round may outlive its shooter).
func report_shot(target: Node, damage: float) -> void:
	if is_instance_valid(character):
		character.report_shot(target, damage)


## `anatomy.hands.punch`.
func punch(hand: int) -> void:
	character.anatomy.hands.punch(hand)


## `anatomy.hands.punch_amount`.
func punch_amount(hand: int) -> float:
	return character.anatomy.hands.punch_amount(hand)


## `anatomy.hands.world`.
func hand_world(hand: int) -> Vector2:
	return character.anatomy.hands.world(hand)


## `weapon.facing()`.
func weapon_facing() -> Vector2:
	return character.weapon.facing()


## `weapon.raise()`.
func raise_amount() -> float:
	return character.weapon.raise()


## `weapon.kick`.
func recoil(hand: int, strength := 1.0) -> void:
	character.weapon.kick(hand, strength)


## `weapon.one_handed()`.
func one_handed() -> bool:
	return character.weapon.one_handed()


## `weapon.muzzle_origin`.
func muzzle_origin(hand: int) -> Vector2:
	return character.weapon.muzzle_origin(hand)


## `weapon.muzzle_height()`.
func muzzle_height() -> float:
	return character.weapon.muzzle_height()


## `weapon.shot_direction`.
func shot_direction(hand: int) -> Vector2:
	return character.weapon.shot_direction(hand)


## `weapon.aim_target()`.
func aim_target() -> Vector2:
	return character.weapon.aim_target()


## `weapon.aim_height()`.
func aim_height() -> float:
	return character.weapon.aim_height()


## `weapon.aim_sway_lift()`.
func aim_sway_lift() -> float:
	return character.weapon.aim_sway_lift()
