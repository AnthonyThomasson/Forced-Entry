extends GameTest
## #270, docs/civilians.md CV16: the human can shoot a civilian. A player aims the pointer at one
## and clicks until it dies.

const PlayerPointer := preload("res://tests/_character/player_pointer_probe.gd")
const AT := Vector2(200, 250)
const CIV := Vector2(450, 250)
const SHOTS := 8


func describe() -> Dictionary:
	return {
		"name": "The human can shoot a civilian",
		"description": "A player aims at a civilian with the pointer and clicks until it dies.",
		"tags": ["ai", "civilian", "player", "input", "projectile"],
		"timeout": 25.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.lock_interaction([&"camera"])
	s.arena(Rect2(0, 0, 900, 500))
	s.switch(&"nav.rebake", false)
	var straight: Dictionary = GunConfig.guns.duplicate(true)
	for gun: StringName in straight:
		straight[gun]["spread_deg"] = 0.0
		straight[gun]["automatic"] = false
	s.set_static(GunConfig, &"guns", straight)
	s.actor(&"you", &"player", AT, { "start_slot": 3 })
	s.actor(&"civ", &"civilian", CIV)


func run(t: TestContext) -> void:
	var you := t.actor(&"you")
	var civ := t.actor(&"civ")
	await t.frames(5)
	# The picture's aim lands on the body the cursor's line meets, a little off its centre.
	await PlayerPointer.aim(t, you, CIV, Vector2.INF, 16.0)
	for i in SHOTS:
		if civ.health.is_dead:
			break
		Input.action_press(Keybinds.FIRE)
		await t.frames(2)
		Input.action_release(Keybinds.FIRE)
		await t.seconds(0.5)
	PlayerPointer.let_go()
	t.check(
		t.happened(&"shot", func(d: Dictionary) -> bool: return d["attacker"] == you),
		"premise: the player fired",
	)
	t.check(
		civ.health.is_dead,
		"the player's rounds kill the civilian (health %.0f)" % civ.health.current,
	)
