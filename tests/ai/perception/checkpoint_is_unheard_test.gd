extends GameTest
## Security checkpoints (#344): no NPC hears an arm or the gate. A defender stands by a
## checkpoint, facing away, while a civilian opens and shuts the gate and an arm: it remembers
## nothing of it and does not turn. A stranger pacing the same spot it does hear.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Own frame: the listener between the gate and the lane out, well within a walk's earshot of both.
const LISTENER := Vector2(120, -150)
const BY_GATE := Vector2(236, -270)
## Behind its back, on the city's side of the unseen line.
const PACE := [Vector2(40, -205), Vector2(200, -205)]
const PARKED := Vector2(-90, 400)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's arm and gate are heard by no NPC",
		"description": "A civilian opens and shuts the gate and an arm beside a defender, which "
			+ "hears nothing of it and does not turn; a stranger's steps there it does hear.",
		"tags": ["ai", "checkpoint", "perception", "hearing", "scripted"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.von_script([{ "pick": "stay" }])
	s.vehicle(&"car", &"car", Maps.at(PARKED.x, PARKED.y), -PI * 0.5)
	s.actor(&"listener", &"defender", Maps.at(LISTENER.x, LISTENER.y),
			{ "movement:speed": 0.0, "facing": Maps.dir(0, 1) })
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"civ", &"puppet", Maps.at(BY_GATE.x, BY_GATE.y), civilian)
	s.actor(&"driver", &"puppet", Maps.at(-190, 600), civilian)
	s.actor(&"stranger", &"puppet", Maps.at(-190, 700), { "faction": Factions.INVADER })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	var brain := t.controller(&"listener", &"debug_memory")
	var listener := t.actor(&"listener") as Node2D
	await t.seconds(1.0)
	var faced: Vector2 = listener.facing
	var since := t.events.size()
	t.check(checkpoint.gate.request_open(t.actor(&"civ")), "the gate opens")
	t.check(checkpoint.arm_out.request_open(car), "the arm opens")
	await t.seconds(1.5)
	checkpoint.gate.request_close()
	checkpoint.arm_out.request_close()
	await t.seconds(1.5)
	var moved := t.events.slice(since).filter(func(e): return e["topic"] == &"checkpoint")
	t.require(moved.size() >= 6, "premise: both opened and shut (%d events)" % moved.size())
	var heard: Array = brain.debug_memory().get("footsteps", [])
	t.check(heard.is_empty(), "the defender remembers no sound of it (%s)" % [heard])
	t.check(listener.facing.dot(faced) > 0.99, "and has not turned (%v)" % listener.facing)
	await _pace(t, brain)


## The control: a stranger pacing by is heard.
func _pace(t: TestContext, brain: Node) -> void:
	var stranger := t.actor(&"stranger") as Node2D
	var puppet := t.puppet(&"stranger")
	stranger.global_position = Maps.at(PACE[0].x, PACE[0].y)
	await t.frames(3)
	for leg: int in [1, 0, 1]:
		puppet.walk_to(Maps.at(PACE[leg].x, PACE[leg].y))
		await t.seconds(1.2)
	t.check(
		not brain.debug_memory().get("footsteps", []).is_empty(),
		"premise: the defender hears a stranger's steps there",
	)
