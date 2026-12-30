extends GameTest
## Ticket #344 rule 7: with the arms up and the gate open, the player, a defender and an invader are
## stopped by the unseen line, one following right behind a civilian too; civilians walk through.
## The checkpoint here is a quarter turn round: out of the district is +x.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a body's centre stops: the line's city face and its radius.
const STOP_Y := -250.0 + 16.0 + 14.0
const PAST := -330.0
const TURNS := 1


func describe() -> Dictionary:
	return {
		"name": "The unseen line stops fighters, not civilians",
		"description": "The arms up and the gate open: the player, a defender and an invader walk "
			+ "and run at the opening and are stopped, a civilian walks through, a fighter close "
			+ "behind another civilian is stopped.",
		"tags": ["checkpoint", "character", "line"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s, TURNS)
	var civilian := { "faction": Factions.CIVILIAN }
	s.vehicle(&"car", &"car", Maps.at(-75, 400, TURNS), 0.0)
	s.actor(&"player", &"player", Maps.at(236, -60, TURNS))
	s.actor(&"defender", &"puppet", Maps.at(75, -60, TURNS), { "faction": Factions.HOUSEHOLD })
	s.actor(&"invader", &"puppet", Maps.at(0, -60, TURNS), { "faction": Factions.INVADER })
	s.actor(&"walker", &"puppet", Maps.at(-170, -60, TURNS), civilian)
	s.actor(&"lead", &"puppet", Maps.at(130, -100, TURNS), civilian)
	s.actor(&"tail", &"puppet", Maps.at(130, -60, TURNS), { "faction": Factions.INVADER })
	s.actor(&"driver", &"puppet", Maps.at(-75, 700, TURNS), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t, TURNS)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	t.check(checkpoint.gate.request_open(t.actor(&"lead")), "the civilian opens the gate")
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(arm.request_open(car), "the civilian's car opens %s" % arm.name)
	await t.seconds(1.2)

	var out := Maps.dir(0, -1, TURNS)
	# out of the district is screen right for the player at this turn
	Input.action_press(Keybinds.MOVE_RIGHT)
	Input.action_press(Keybinds.RUN)
	for id: StringName in [&"defender", &"invader", &"walker"]:
		t.puppet(id).walk(out)
		t.puppet(id).set_run(true)
	t.puppet(&"lead").walk(out)
	t.puppet(&"tail").walk(out)
	await t.seconds(3.0)
	Input.action_release(Keybinds.MOVE_RIGHT)
	Input.action_release(Keybinds.RUN)

	for id: StringName in [&"player", &"defender", &"invader", &"tail"]:
		var y := _own(t.actor(id)).y
		t.check(y >= STOP_Y - 2.0, "%s is stopped at the line (y %.0f)" % [id, y])
		t.check(y <= STOP_Y + 4.0, "%s walked up to the line (y %.0f)" % [id, y])
	for id: StringName in [&"walker", &"lead"]:
		var y := _own(t.actor(id)).y
		t.check(y < PAST, "%s walks through (y %.0f)" % [id, y])


## Where `who` stands in the checkpoint's own frame.
func _own(who: Node) -> Vector2:
	return Maps.frame(TURNS).affine_inverse() * (who as Node2D).global_position
