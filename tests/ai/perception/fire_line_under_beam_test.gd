extends GameTest
## P6 (docs/cover-and-stance.md): a rise needs headroom, and the AI's choice to fire knows it. A
## character ducked behind a sofa under a beam hung at 40 to 60 px cannot rise to the fire-over
## pose (its head top is 52 px), so its round would leave from the duck into the sofa: the
## trigger's gate (`AgentVision.fire_line_clear`) does not call that line clear. The same lane with
## no beam is clear, and the shots bear both answers out.

const AgentVision := preload("res://scenes/ai/perception/agent_vision.gd")
## Each shooter stands 25 px short of its sofa's back (its west face at x 375).
const SHOOTERS := { &"beam": Vector2(350, 130), &"open": Vector2(350, 370) }
const SOFA_X := 400.0
const TARGET_X := 700.0
## The beam's plan outline, about the shooter under it and short of the sofa.
const BEAM := Rect2(320, 90, 50, 80)
const CLEAR := { &"beam": false, &"open": true }


func describe() -> Dictionary:
	return {
		"name": "The AI does not judge a line clear when the rise to fire has no headroom",
		"description": "Ducked behind a sofa under a beam at 40 to 60 px, the rise to fire over "
			+ "has no room: the AI's fire line is not clear and no round reaches the body beyond. "
			+ "The same lane with no beam is clear, rises and hits.",
		"tags": ["ai", "perception", "posture", "rise", "cover", "3d"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.set_static(BloodConfig, &"enabled", false)
	s.set_static(BallisticsPenetrationConfig, &"min_speed", 1.0e9)
	s.set_static(CharacterRiseConfig, &"rise_time", 0.2)
	s.set_static(CharacterPostureConfig, &"change_time", 0.0)
	var straight: Dictionary = GunConfig.guns.duplicate(true)
	for gun: StringName in straight:
		straight[gun]["spread_deg"] = 0.0
		straight[gun]["automatic"] = true
	s.set_static(GunConfig, &"guns", straight)
	var sofa := WorldGen.object_definition("sofa").duplicate()
	sofa["size"] = Vector2(50, 120)
	for lane: StringName in SHOOTERS:
		var at: Vector2 = SHOOTERS[lane]
		s.object(
			StringName("sofa_%s" % lane), sofa, Vector2(SOFA_X, at.y), { "facing": Vector2.RIGHT }
		)
		s.actor(
			StringName("shooter_%s" % lane),
			&"puppet",
			at,
			{ "start_slot": 3, "health:maximum": 100_000.0 },
		)
		s.actor(
			StringName("target_%s" % lane),
			&"puppet",
			Vector2(TARGET_X, at.y),
			{ "health:maximum": 100_000.0 },
		)


func run(t: TestContext) -> void:
	await _duck_with_one_under_a_beam(t)
	var vision := AgentVision.new()
	for lane: StringName in SHOOTERS:
		var target := _target(t, lane)
		t.expect_eq(
			vision.fire_line_clear(_shooter(t, lane), target, target.global_position),
			CLEAR[lane],
			"the AI's fire line in the %s lane" % lane,
		)
		t.puppet(StringName("shooter_%s" % lane)).hold_fire(true)
	await t.seconds(1.2)
	for lane: StringName in SHOOTERS:
		var shooter := _shooter(t, lane)
		var fired := t.events_of(&"shot", func(d): return d["attacker"] == shooter)
		t.require(not fired.is_empty(), "premise: the %s shooter fires" % lane)
		var victim := _target(t, lane)
		var hits := t.events_of(&"hit", func(d): return d["victim"] == victim).size()
		t.expect_eq(hits > 0, CLEAR[lane], "rounds reaching the %s body (%d)" % [lane, hits])
	t.expect_eq(
		_shooter(t, &"beam").posture.pose(),
		BodyHeights.DUCK,
		"the shooter under the beam stays ducked",
	)
	t.expect_eq(
		_shooter(t, &"open").posture.pose(),
		BodyHeights.FIRE_OVER,
		"the one in the open has risen",
	)


## Both shooters ducked and aiming, then the beam hung over one (a standing body would be shoved out
## from under it): it has no room to rise, the other has.
func _duck_with_one_under_a_beam(t: TestContext) -> void:
	await t.frames(3)
	for lane: StringName in SHOOTERS:
		t.require(
			_shooter(t, lane).posture.set_stance(&"crouch"),
			"premise: the %s shooter ducks" % lane,
		)
		t.puppet(StringName("shooter_%s" % lane)).aim_at(_target(t, lane))
	await t.frames(3)
	var beam := StaticBody3D.new()
	beam.collision_layer = PhysicsLayers.TWIN_WORLD
	beam.collision_mask = 0
	beam.add_child(TwinShapes.box(BEAM, Transform2D.IDENTITY, 40.0, 60.0))
	t.world.twin_space().add_child(beam)
	await t.seconds(0.6)
	t.require(
		_shooter(t, &"beam").global_position.distance_to(SHOOTERS[&"beam"]) < 1.0,
		"premise: the ducked body fits under the beam where it stands",
	)
	t.require(
		not _shooter(t, &"beam").posture.has_room_for(BodyHeights.FIRE_OVER),
		"premise: under the beam there is no room to rise",
	)
	t.require(
		_shooter(t, &"open").posture.has_room_for(BodyHeights.FIRE_OVER),
		"premise: in the open there is",
	)


func _shooter(t: TestContext, lane: StringName) -> Node:
	return t.actor(StringName("shooter_%s" % lane))


func _target(t: TestContext, lane: StringName) -> Node:
	return t.actor(StringName("target_%s" % lane))
