class_name CharacterItemMagazines extends ItemUserMagazines
## The character's spare magazines as its items see them (`character.item_user.magazines`, Items'
## `ItemUserMagazines`): forwarded to `character.weapon.ammo`, which carries them.

## The character carrying the magazines.
var character: Node2D


## The magazines of `host`.
func _init(host: Node2D) -> void:
	character = host


## `weapon.ammo.best_magazine`.
func best_magazine(gun: StringName) -> Magazine:
	return character.weapon.ammo.best_magazine(gun)


## `weapon.ammo.take_magazine`.
func take_magazine(gun: StringName) -> Magazine:
	return character.weapon.ammo.take_magazine(gun)


## `weapon.ammo.stow_magazine`.
func stow_magazine(mag: Magazine) -> void:
	character.weapon.ammo.stow_magazine(mag)
