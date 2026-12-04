extends UnitSuite
## Native unit suite (pure logic) for `NavBands.helpers_for`: the helper threads of a banded bake
## (`domain-navigation`, `baker.md`, "A big floor is baked in bands"). A bake's threads, its own and
## its helpers, are no more than a third of the machine's processors, and a bake that wants a helper
## has one on any machine.

## A floor is cut into four bands at most, and a planning bake wants a thread to each.
const BANDS := 4
const WANTED := 3


func test_a_machine_of_12_threads_or_more_gives_a_planning_bake_a_thread_to_a_band() -> void:
	for processors: int in [12, 16, 32]:
		assert_int(NavBands.helpers_for(WANTED, BANDS, processors)).is_equal(3)


func test_a_smaller_machine_keeps_a_bake_to_a_third_of_its_processors() -> void:
	# `[processors, helpers]`
	for row: Array in [[11, 2], [9, 2], [8, 1], [6, 1]]:
		assert_int(NavBands.helpers_for(WANTED, BANDS, row[0])).is_equal(row[1])


func test_a_bake_that_wants_a_helper_has_one_on_the_smallest_machine() -> void:
	for processors: int in [1, 2, 4]:
		assert_int(NavBands.helpers_for(WANTED, BANDS, processors)).is_equal(1)
		assert_int(NavBands.helpers_for(1, BANDS, processors)).is_equal(1)


func test_a_bake_has_no_more_helpers_than_it_wants_or_its_bands_leave() -> void:
	assert_int(NavBands.helpers_for(1, BANDS, 32)).is_equal(1)
	assert_int(NavBands.helpers_for(0, BANDS, 32)).is_equal(0)
	assert_int(NavBands.helpers_for(WANTED, 2, 32)).is_equal(1)
	assert_int(NavBands.helpers_for(WANTED, 1, 32)).is_equal(0)
