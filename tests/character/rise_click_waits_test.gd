extends GameTest
## P6 (docs/cover-and-stance.md), the trigger during a rise: a `weapon.shoot()` on a
## semi-automatic gun that comes while the body rises over its cover is not lost to the rise, and it
## is taken once. It fires when the rise is done (one round, not two, however long the rise and
## however many clicks it took meanwhile), and one whose rise is dropped first (the body stands up),
## or whose gun is put away, is void: it does not fire later. The weapon keeps it, so it is the same
## for the player's mouse button and for the scripted controller. A `shoot(false)`, the pull of a
## controller that fires on its own beat, is not kept.

const SOFA_X := 400.0
## 25 px short of the sofa's back (its west face at x 375).
const SHOOTER_X := 350.0
const TARGET_X := 700.0
const PLAYER_Y := 150.0
const PUPPET_Y := 450.0
const RISE_TIME := 0.3
const DWELL := 0.4
## The pistol both start with, and the puppet's second gun.
const PISTOL_SLOT := 3
const SMG_SLOT := 5


func describe() -> Dictionary:
	return {
		"name": "A click during the rise fires once after it, and stand-up voids it",
		"description": "A crouched player and a crouched puppet, each behind a sofa, click a "
			+ "semi-automatic gun: no round while it rises, one round once it has, never a second "
			+ "from the same rise; a click followed by standing up, or by putting the gun away, "
			+ "before the rise ends fires nothing; nor does a pull that asks not to be kept.",
		"tags": ["character", "posture", "crouch", "rise", "player", "input"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()  # the aim reads the plain window's pointer, which the test injects
	s.lock_interaction([&"camera"])
	s.arena(Rect2(0, 0, 900, 600))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.set_static(BloodConfig, &"enabled", false)
	s.set_static(CharacterRiseConfig, &"rise_time", RISE_TIME)
	s.set_static(CharacterRiseConfig, &"dwell", DWELL)
	s.set_static(CharacterPostureConfig, &"change_time", 0.0)
	var straight: Dictionary = GunConfig.guns.duplicate(true)
	for gun: StringName in straight:
		straight[gun]["spread_deg"] = 0.0
		straight[gun]["automatic"] = false
	s.set_static(GunConfig, &"guns", straight)
	var sofa := WorldGen.object_definition("sofa").duplicate()
	sofa["size"] = Vector2(50, 120)
	for lane: Array in [[&"sofa", PLAYER_Y], [&"other_sofa", PUPPET_Y]]:
		s.object(lane[0], sofa, Vector2(SOFA_X, lane[1]), { "facing": Vector2.RIGHT })
	var tough := { "max_health": 100_000.0 }
	var armed := tough.merged({ "start_slot": PISTOL_SLOT })
	s.actor(&"you", &"player", Vector2(SHOOTER_X, PLAYER_Y), armed)
	s.actor(&"target", &"puppet", Vector2(TARGET_X, PLAYER_Y), tough)
	s.actor(&"bot", &"puppet", Vector2(SHOOTER_X, PUPPET_Y), armed)
	s.actor(&"bot_target", &"puppet", Vector2(TARGET_X, PUPPET_Y), tough)


func run(t: TestContext) -> void:
	var you := t.actor(&"you")
	var bot := t.actor(&"bot")
	t.require(you.posture.set_stance(&"crouch"), "premise: the player ducks")
	t.require(bot.posture.set_stance(&"crouch"), "premise: the puppet ducks")
	t.puppet(&"bot").aim_at(t.actor(&"bot_target"))
	await t.seconds(0.6)
	# Once the camera has settled on the player: the screen point of the target then is the aim.
	var target_at := Vector2(TARGET_X, PLAYER_Y)
	Pointer.inject(Pointer.screen_of(you, target_at))
	await t.frames(2)
	var aimed: float = you.weapon.aim_target().distance_to(target_at)
	t.expect_near(aimed, 0.0, 8.0, "premise: the player aims at the target")

	await _check(t, &"you", func(): await _click(t))
	Pointer.release()
	await _check(t, &"bot", func(): await _pull(t))
	await _check_unkept(t, &"bot")


## The scenario for the actor `id`, whose one pull of the trigger `click` is.
func _check(t: TestContext, id: StringName, click: Callable) -> void:
	var body := t.actor(id)
	t.expect_eq(body.posture.pose(), BodyHeights.DUCK, "%s: ducked until it fires" % id)

	await click.call()
	t.expect_eq(body.posture.pose(), BodyHeights.FIRE_OVER, "%s: the click makes it rise" % id)
	await click.call()
	t.require(body.posture.is_rising(), "premise: %s clicked again mid-rise" % id)
	t.expect_eq(_rounds(t, id), 0, "%s: no round leaves while it rises" % id)
	await t.seconds(RISE_TIME + 0.05)
	t.expect_eq(_rounds(t, id), 1, "%s: the click's round leaves once it has risen" % id)
	await t.seconds(0.3)
	t.expect_eq(_rounds(t, id), 1, "%s: and the two clicks fire it once, not again" % id)
	await _duck_again(t, body)

	await click.call()
	t.require(body.posture.set_stance(&"stand"), "premise: %s stands up mid-rise" % id)
	await t.seconds(RISE_TIME + 0.4)
	t.expect_eq(_rounds(t, id), 1, "%s: the click that lost its rise fires nothing" % id)
	t.require(body.posture.set_stance(&"crouch"), "premise: %s ducks again" % id)
	await t.seconds(0.6)

	await click.call()
	t.require(body.posture.is_rising(), "premise: %s is rising with the pistol" % id)
	body.inventory.select_slot(SMG_SLOT)
	await t.seconds(RISE_TIME + 0.4)
	t.expect_eq(_rounds(t, id), 1, "%s: a click does not fire the gun swapped in after it" % id)


## A `shoot(false)` mid-rise (an AI controller's, which counts only the rounds its own pulls put
## out): no round of it leaves after the rise.
func _check_unkept(t: TestContext, id: StringName) -> void:
	var body := t.actor(id)
	body.inventory.select_slot(PISTOL_SLOT)
	await _duck_again(t, body)
	body.weapon.shoot(false)
	t.require(body.posture.is_rising(), "premise: %s's unkept pull makes it rise" % id)
	await t.seconds(RISE_TIME + 0.3)
	t.expect_eq(_rounds(t, id), 1, "%s: a pull not to be kept fires nothing later" % id)


func _duck_again(t: TestContext, body: Node) -> void:
	await t.seconds(DWELL + 0.3)
	t.require(body.posture.pose() == BodyHeights.DUCK, "premise: ducked again")


## Press the fire button for two frames, as a click does, and leave it a frame after.
func _click(t: TestContext) -> void:
	Input.action_press(Keybinds.FIRE)
	await t.frames(2)
	Input.action_release(Keybinds.FIRE)
	await t.frames(1)


## The puppet's click: one `shoot()`, given the same frames.
func _pull(t: TestContext) -> void:
	t.puppet(&"bot").shoot()
	await t.frames(3)


func _rounds(t: TestContext, id: StringName) -> int:
	return t.events_of(&"shot", func(d): return d["attacker"] == t.actor(id)).size()
