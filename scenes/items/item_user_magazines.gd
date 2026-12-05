class_name ItemUserMagazines extends RefCounted
## Items domain: an item user's spare magazines, `ItemUser.magazines`: what a gun's reload
## (`GunAmmo`) asks of them and gives back. The domain that holds items subclasses it (Character's
## `CharacterItemMagazines`); this base carries none.


## The carried magazine for `gun` holding the most rounds (null with none); it stays carried.
func best_magazine(_gun: StringName) -> Magazine:
	return null


## Take `best_magazine(gun)` out of the carried store (null with none): an item loading it.
func take_magazine(_gun: StringName) -> Magazine:
	return null


## Carry `mag` (a magazine an item has taken out of a gun).
func stow_magazine(_mag: Magazine) -> void:
	pass
