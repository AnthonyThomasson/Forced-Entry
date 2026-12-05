extends UnitSuite
## Native unit suite (pure logic): `GrenadeConfig.blast_spec`, the one place a grenade row's effect
## numbers become the burst's typed `BlastSpec`. The expected numbers are the tables of
## `docs/grenades.md` (G7, G8, G11, G12).


func test_a_frag_carries_its_blast() -> void:
	var blast := GrenadeConfig.blast_spec(&"frag").blast
	assert_float(blast.radius).is_equal(250.0)
	assert_float(blast.kill_radius).is_equal(120.0)
	assert_float(blast.damage).is_equal(60.0)
	assert_float(blast.impulse).is_equal(12_000.0)
	assert_float(blast.max_speed).is_equal(700.0)


func test_a_frag_carries_its_fragments() -> void:
	var fragments := GrenadeConfig.blast_spec(&"frag").fragments
	assert_int(fragments.count).is_equal(40)
	assert_float(fragments.damage).is_equal(12.0)
	assert_float(fragments.speed).is_equal(3600.0)
	assert_float(fragments.max_range).is_equal(500.0)
	assert_float(fragments.penetration).is_equal(0.4)
	assert_float(fragments.flatness).is_equal(6.0)


func test_a_stun_carries_its_flash_and_bang() -> void:
	var spec := GrenadeConfig.blast_spec(&"stun")
	assert_float(spec.flash.radius).is_equal(400.0)
	assert_float(spec.flash.full).is_equal(100.0)
	assert_float(spec.flash.max_blind).is_equal(5.0)
	assert_float(spec.flash.cover_reach).is_equal(30.0)
	assert_float(spec.bang.radius).is_equal(350.0)
	assert_float(spec.bang.max_deaf).is_equal(6.0)
	assert_float(spec.bang.wall_factor).is_equal(0.4)
	assert_float(spec.bang.point_blank).is_equal(30.0)
	assert_float(spec.bang.point_blank_damage).is_equal(5.0)


## A part a row says nothing of is left doing nothing: a frag neither blinds nor deafens, a stun
## neither blasts nor throws fragments.
func test_a_part_the_row_lacks_does_nothing() -> void:
	var frag := GrenadeConfig.blast_spec(&"frag")
	assert_float(frag.flash.radius).is_equal(0.0)
	assert_float(frag.flash.cover_reach).is_equal(INF)
	assert_float(frag.bang.radius).is_equal(0.0)
	assert_float(frag.bang.wall_factor).is_equal(1.0)
	var stun := GrenadeConfig.blast_spec(&"stun")
	assert_float(stun.blast.radius).is_equal(0.0)
	assert_float(stun.blast.max_speed).is_equal(INF)
	assert_int(stun.fragments.count).is_equal(0)


## A spec nobody filled does nothing, with every number its own: no radius, damage, shove, blindness
## or deafness; a shove and a flash's cover uncapped; a wall muffling nothing; and a fragment, were
## there any, the pistol round's speed and reach, spread evenly over the sphere.
func test_a_new_spec_holds_every_default() -> void:
	var spec := BlastSpec.new()
	assert_float(spec.blast.radius).is_equal(0.0)
	assert_float(spec.blast.kill_radius).is_equal(0.0)
	assert_float(spec.blast.damage).is_equal(0.0)
	assert_float(spec.blast.impulse).is_equal(0.0)
	assert_float(spec.blast.max_speed).is_equal(INF)
	assert_int(spec.fragments.count).is_equal(0)
	assert_float(spec.fragments.damage).is_equal(10.0)
	assert_float(spec.fragments.speed).is_equal(-1.0)
	assert_float(spec.fragments.max_range).is_equal(-1.0)
	assert_float(spec.fragments.penetration).is_equal(1.0)
	assert_float(spec.fragments.flatness).is_equal(1.0)
	assert_float(spec.flash.radius).is_equal(0.0)
	assert_float(spec.flash.full).is_equal(0.0)
	assert_float(spec.flash.max_blind).is_equal(0.0)
	assert_float(spec.flash.cover_reach).is_equal(INF)
	assert_float(spec.bang.radius).is_equal(0.0)
	assert_float(spec.bang.max_deaf).is_equal(0.0)
	assert_float(spec.bang.wall_factor).is_equal(1.0)
	assert_float(spec.bang.point_blank).is_equal(0.0)
	assert_float(spec.bang.point_blank_damage).is_equal(0.0)


## Each call is a spec of its own: changing one leaves the kind's numbers as they are.
func test_a_spec_is_the_caller_s_own() -> void:
	GrenadeConfig.blast_spec(&"frag").fragments.count = 0
	assert_int(GrenadeConfig.blast_spec(&"frag").fragments.count).is_equal(40)
