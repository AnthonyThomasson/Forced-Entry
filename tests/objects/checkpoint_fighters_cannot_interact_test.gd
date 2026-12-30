extends GameTest
## Ticket #344 rules 5 and 9: a fighter gets no prompt at the arm or the gate and cannot open,
## raise or break them by Space, scroll, punch, kick, shots, a blast or ramming. Rounds stop on the
## hardware, which never moves. The fighters stand beyond the unseen line, put there, so it is the
## hardware that refuses them and not the line.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where each fighter stands: beside the gate, and at the arm's boom.
const BY_GATE := Vector2(236, -325)
const BY_ARM := Vector2(75, -320)


func describe() -> Dictionary:
	return {
		"name": "Fighters cannot interact with a checkpoint's arm or gate",
		"description": "The player, a defender and an invader try every way at the gate and the "
			+ "arm, a car rams the arm; nothing opens or moves, and rounds stop on the hardware.",
		"tags": ["checkpoint", "objects", "arm", "gate", "bullet", "blast"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.vehicle(&"car", &"car", Maps.at(-75, 300), PI * 0.5)
	var far := 640.0
	s.actor(&"player", &"puppet", Maps.at(-200, far), { "start_slot": 2 })
	s.actor(&"defender", &"puppet", Maps.at(-140, far),
			{ "faction": Factions.HOUSEHOLD, "start_slot": 2 })
	s.actor(&"invader", &"puppet", Maps.at(-80, far),
			{ "faction": Factions.INVADER, "start_slot": 3 })
	s.actor(&"behind_gate", &"puppet", Maps.at(236, -360),
			{ "faction": Factions.CIVILIAN, "health:maximum": 100.0 })
	s.actor(&"behind_arm", &"puppet", Maps.at(75, -370),
			{ "faction": Factions.CIVILIAN, "health:maximum": 100.0 })
	s.actor(&"beside", &"puppet", Maps.at(-200, -370),
			{ "faction": Factions.CIVILIAN, "health:maximum": 100.0 })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var parts: Array = [checkpoint.gate, checkpoint.arm_in, checkpoint.arm_out]
	var poses := {}
	for part: CheckpointPart in parts:
		t.check(not part.is_in_group(&"doors"), "%s is no door to anyone" % part.name)
		t.check(not part.has_method(&"get_interactions"), "%s offers no interaction" % part.name)
		t.check(not part.has_method(&"apply_impulse"), "%s is no pushable" % part.name)
		poses[part] = TwinSpace.twin_for(part).global_transform
	await _by_hand(t, checkpoint)
	await _by_blast(t, checkpoint)
	await _by_shots(t, checkpoint)
	await _by_ramming(t)
	await t.seconds(0.5)
	for part: CheckpointPart in parts:
		t.expect_near(part.open_amount(), 0.0, 0.001, "%s is still shut" % part.name)
		t.check(
			TwinSpace.twin_for(part).global_transform.is_equal_approx(poses[part]),
			"%s has not moved" % part.name,
		)


## Space, the wheel, punches and kicks from right beside the gate and the arm.
func _by_hand(t: TestContext, checkpoint: Checkpoint) -> void:
	for id: StringName in [&"player", &"defender", &"invader"]:
		for spot: Vector2 in [BY_GATE, BY_ARM]:
			var who := t.actor(id) as Node2D
			var home := who.global_position
			who.global_position = Maps.at(spot.x, spot.y)
			var puppet := t.puppet(id)
			puppet.aim_at(Maps.at(spot.x, -290.0 if spot == BY_ARM else -300.0))
			await t.frames(3)
			t.check(who.use.interact_target().is_empty(), "%s gets no prompt at %v" % [id, spot])
			puppet.use()
			puppet.turn_door(5.0)
			puppet.punch()
			await t.seconds(0.6)
			puppet.kick()
			await t.seconds(0.9)
			who.global_position = home
			await t.frames(2)
	t.check(checkpoint.gate.open_amount() == 0.0, "nothing opened the gate")


## A frag blast beside the gate and at the arm: the hardware takes nothing.
func _by_blast(t: TestContext, checkpoint: Checkpoint) -> void:
	var spec := GrenadeConfig.blast_spec(&"frag")
	for point: Vector2 in [Vector2(236, -270), Vector2(75, -270)]:
		Explosion.frag(Maps.at(point.x, point.y), t.world.house, null, spec)
		await t.seconds(1.0)
	t.check(checkpoint.gate.open_amount() == 0.0, "the blast opened nothing")


## Rounds fired from the city side at the gate and the arm stop there.
func _by_shots(t: TestContext, checkpoint: Checkpoint) -> void:
	var shooter := t.puppet(&"invader")
	var cases := [
		[checkpoint.gate, Vector2(236, -120), Maps.at(236, -360), 30.0, &"behind_gate"],
		[checkpoint.arm_out, Vector2(75, -120), Maps.at(75, -290), 39.0, &"behind_arm"],
	]
	for case: Array in cases:
		var part: CheckpointPart = case[0]
		var victim := t.actor(case[4])
		var health: float = victim.health.current
		t.actor(&"invader").global_position = Maps.at(case[1].x, case[1].y)
		await t.frames(2)
		shooter.aim_at(case[2], case[3])
		await t.seconds(0.6)
		var since := t.events.size()
		shooter.shoot()
		await t.seconds(0.5)
		var struck := t.events.slice(since).filter(
			func(e): return e["topic"] == &"hit" and e["data"]["victim"] == part
		)
		t.check(not struck.is_empty(), "the round strikes %s" % part.name)
		t.expect_near(victim.health.current, health, 0.001, "and stops on %s" % part.name)


## A fighter's car put beyond the arm with the fighter aboard (no fighter can get there itself)
## rams it from outside: the car stops, the arm does not move.
func _by_ramming(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	var invader := t.actor(&"defender") as Node2D
	invader.global_position = Maps.at(-75, 500)
	await t.frames(2)
	if not t.require(
			await VehicleRide.board_by(t, &"defender", car, &"front_left"), "the fighter gets in"
	):
		return
	await VehicleRide.move_vehicle(t, car, Maps.at(-75, -600), PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	var puppet := t.puppet(&"defender")
	puppet.drive(1.0, 0.0, false)
	await t.seconds(2.5)
	puppet.drive(0.0, 0.0, false)
	var stood := Maps.frame().affine_inverse() * car.global_position
	t.check(stood.y > -450.0, "the car reaches the arm (at %v)" % stood)
	t.check(stood.y < -390.0, "and is stopped by it (at %v)" % stood)
