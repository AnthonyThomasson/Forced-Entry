extends UnitSuite
## Native unit suite (pure logic): what an item answers about its kind (interface 6), so its holder
## never probes for a gun id or a capacity: whether it is a gun, whether it takes ammo, and whether
## it is used up (a counted item with none left).


## `[is_gun, takes_ammo, is_depleted]` of `item`.
func _answers(item: Item) -> Array:
	return [item.is_gun(), item.takes_ammo(), item.is_depleted()]


func test_a_gun_is_a_gun_that_takes_ammo() -> void:
	for slot: int in [3, 5, 6]:  # pistol, SMG, rifle
		assert_array(_answers(ItemRegistry.create(slot))).is_equal([true, true, false])


func test_an_empty_gun_still_takes_ammo_and_is_not_used_up() -> void:
	var pistol := ItemRegistry.create(3, 0)
	assert_int(pistol.ammo.rounds_loaded()).is_equal(0)
	assert_array(_answers(pistol)).is_equal([true, true, false])
	(pistol.ammo as GunAmmo).magazine = null
	assert_array(_answers(pistol)).is_equal([true, true, false])


func test_fists_and_a_key_are_none_of_the_three() -> void:
	assert_array(_answers(FistsItem.new())).is_equal([false, false, false])
	assert_array(_answers(KeyItem.new())).is_equal([false, false, false])


func test_a_grenade_stack_is_used_up_only_at_none_left() -> void:
	var frags := ItemRegistry.create(ItemRegistry.FRAG_SLOT, 2) as GrenadeItem
	assert_array(_answers(frags)).is_equal([false, false, false])
	frags.count = 1
	assert_array(_answers(frags)).is_equal([false, false, false])
	frags.count = 0
	assert_array(_answers(frags)).is_equal([false, false, true])
