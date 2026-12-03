extends GameTest
## P6 (docs/cover-and-stance.md): a rise ends when the body does what ends it. Standing up (and
## crouching again) drops it, with no stale rise left to come back; a reload under way does not hold
## it (nothing fires, so the dwell runs out and the body ducks) and the body rises again for the
## first round after the reload; a death mid-rise drops it (nothing of the rise is left on a
## corpse).

const SOFA_AT := Vector2(400, 250)
const SHOOTER_AT := Vector2(350, 250)
const TARGET_AT := Vector2(700, 250)
const RISE_TIME := 0.1
const DWELL := 0.3


func describe() -> Dictionary:
	return {
		"name": "A rise is dropped by standing up and by death, and a reload does not hold it",
		"description": "A ducked pistol shooter behind a sofa, risen: standing up drops the "
			+ "rise (and a new crouch is the duck); a reload lets it duck and it rises again for "
			+ "the next round; a death clears it.",
		"tags": ["character", "posture", "crouch", "rise", "ammo", "death"],
		"timeout": 25.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.set_static(BloodConfig, &"enabled", false)
	s.set_static(CharacterRiseConfig, &"rise_time", RISE_TIME)
	s.set_static(CharacterRiseConfig, &"dwell", DWELL)
	s.set_static(CharacterPostureConfig, &"change_time", 0.0)
	var straight: Dictionary = GunConfig.guns.duplicate(true)
	for gun: StringName in straight:
		straight[gun]["spread_deg"] = 0.0
		straight[gun]["automatic"] = true
	s.set_static(GunConfig, &"guns", straight)
	var sofa := WorldGen.object_definition("sofa").duplicate()
	sofa["size"] = Vector2(50, 120)
	s.object(&"sofa", sofa, SOFA_AT, { "facing": Vector2.RIGHT })
	s.actor(&"shooter", &"puppet", SHOOTER_AT, { "start_slot": 3, "health:maximum": 50.0 })
	s.actor(&"target", &"puppet", TARGET_AT, { "health:maximum": 100_000.0 })


func run(t: TestContext) -> void:
	var shooter := t.actor(&"shooter")
	var puppet := t.puppet(&"shooter")
	t.require(shooter.posture.set_stance(&"crouch"), "premise: the shooter ducks")
	puppet.aim_at(t.actor(&"target"))
	await t.seconds(0.5)

	# Stand up mid-dwell.
	puppet.hold_fire(true)
	await t.seconds(RISE_TIME + 0.2)
	t.expect_eq(shooter.posture.pose(), BodyHeights.FIRE_OVER, "premise: risen")
	puppet.hold_fire(false)
	t.require(shooter.posture.set_stance(&"stand"), "it stands up")
	t.expect_eq(shooter.posture.pose(), BodyHeights.STAND, "standing")
	t.require(shooter.posture.set_stance(&"crouch"), "it crouches again")
	t.expect_eq(shooter.posture.pose(), BodyHeights.DUCK, "the new crouch is the duck")
	t.check(not shooter.posture.is_rising(), "and nothing is rising")
	await t.seconds(0.3)

	await _check_stood_mid_rise(t)
	await _check_reload(t)
	await _check_death_mid_rise(t)


## Stood while the body is still taking its rise time, as an interaction or a ride stands it: no
## rise is left to wait for. (Asked before any crouch, which would drop a leftover rise itself.)
func _check_stood_mid_rise(t: TestContext) -> void:
	var shooter := t.actor(&"shooter")
	if not await _start_a_rise(t):
		return
	shooter.posture.stand_up()
	t.check(not shooter.posture.is_rising(), "stood up mid-rise, no rise is left")
	t.require(shooter.posture.set_stance(&"crouch"), "it crouches after it")
	await t.seconds(0.3)


## A reload does not hold the rise: the body ducks, and rises again for the next round.
func _check_reload(t: TestContext) -> void:
	var shooter := t.actor(&"shooter")
	var puppet := t.puppet(&"shooter")
	var fired := _rounds(t)
	puppet.hold_fire(true)
	await t.until(func(): return _rounds(t) >= fired + 2, 3.0)
	puppet.reload()
	await t.frames(2)
	t.require(shooter.weapon.ammo.is_reloading(), "premise: it is reloading")
	var before := _rounds(t)
	await t.seconds(DWELL + 0.4)
	t.expect_eq(shooter.posture.pose(), BodyHeights.DUCK, "reloading, it ducks again")
	t.expect_eq(_rounds(t), before, "and fires nothing meanwhile")
	var again := await t.until(func(): return _rounds(t) > before, 5.0)
	t.check(again, "after the reload it fires again")
	t.expect_eq(shooter.posture.pose(), BodyHeights.FIRE_OVER, "having risen for it")


## Killed while the body is still taking its rise time: the corpse is not left rising.
func _check_death_mid_rise(t: TestContext) -> void:
	var shooter := t.actor(&"shooter")
	if not await _start_a_rise(t):
		return
	shooter.health.take_damage(1000.0)
	t.check(shooter.health.is_dead, "premise: it dies")
	t.check(not shooter.posture.is_rising(), "nothing of the rise is left on the corpse")
	t.expect_eq(shooter.posture.pose(), BodyHeights.STAND, "which falls from standing")


## Let the crouched shooter duck again, then pull the trigger and stop on the frame its rise starts
## (false: no rise started, which fails the test).
func _start_a_rise(t: TestContext) -> bool:
	var shooter := t.actor(&"shooter")
	var puppet := t.puppet(&"shooter")
	puppet.hold_fire(false)
	await t.until(func(): return shooter.posture.pose() == BodyHeights.DUCK, DWELL + 1.0)
	puppet.hold_fire(true)
	await t.until(func(): return shooter.posture.is_rising(), 2.0)
	puppet.hold_fire(false)
	return t.require(shooter.posture.is_rising(), "premise: it is rising")


func _rounds(t: TestContext) -> int:
	return t.events_of(&"shot", func(d): return d["attacker"] == t.actor(&"shooter")).size()
