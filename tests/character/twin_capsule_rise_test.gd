extends GameTest
## A ducked character that rises over its cover to fire (`CharacterPosture`, D7) is as tall in the
## twin space (`CharacterTwin`, #194) as the pose it rose to: crouched 36 px, risen to the fire-over
## pose that pose's head top, dropped back 36 again.

const Probe := preload("res://tests/_general/twin_probe.gd")
const AT := Vector2(300, 250)
## A sofa 25 px ahead of the body: the cover it rises to fire over.
const SOFA_AT := Vector2(350, 250)
const DWELL := 0.2
const CHARACTERS := PhysicsLayers.TWIN_CHARACTER


func describe() -> Dictionary:
	return {
		"name": "A character's twin is as tall as the pose it rose to",
		"description": "Crouched the twin is the duck's head top; risen to the fire-over pose, its "
			+ "pose's; dropped back, the duck's again.",
		"tags": ["twins", "3d", "heights", "posture", "rise", "character"],
		"timeout": 8.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 500))
	s.set_static(CharacterPostureConfig, &"change_time", 0.0)
	s.set_static(CharacterRiseConfig, &"dwell", DWELL)
	var sofa := WorldGen.object_definition("sofa").duplicate()
	sofa["size"] = Vector2(50, 120)
	s.object(&"sofa", sofa, SOFA_AT, { "facing": Vector2.RIGHT })
	s.actor(&"puppet", &"puppet", AT)


func run(t: TestContext) -> void:
	await t.frames(3)
	var body := t.actor(&"puppet")
	t.require(body.posture.set_stance(&"crouch"), "premise: it can crouch")
	await t.frames(3)
	var duck := BodyHeights.head_top(BodyHeights.DUCK)
	var over := BodyHeights.head_top(BodyHeights.FIRE_OVER)
	t.require(over > duck + 1.0, "premise: the fire-over pose is taller than the duck")
	t.expect_near(Probe.top_at(t, AT, CHARACTERS), duck, 0.5, "crouched it is the duck's height")
	body.posture.rise_for_shot(Vector2.RIGHT, 200.0, -1.0)  # level, short of the arena's wall
	await t.frames(3)
	t.expect_near(Probe.top_at(t, AT, CHARACTERS), over, 0.5, "risen it is the fire-over pose's")
	await t.seconds(DWELL + 0.1)
	t.expect_near(Probe.top_at(t, AT, CHARACTERS), duck, 0.5, "dropped back it is the duck's again")
