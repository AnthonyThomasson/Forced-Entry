extends GameTest
## Ticket #344: the still hardware at a checkpoint's arm (posts, booth, jersey barriers, chain-link
## fence) stops rounds, never moves or breaks under shots, a blast or a car, and gives a fighter no
## prompt and nothing to push or open. Chain-link and the steel posts are seen through, as the steel
## mesh gate is; the booth and barriers hide what is behind them.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const PARKED := Vector2(-600, 600)
## Rounds fired north (out of the district), from 100 px on the city side of each piece and aimed
## at it: `[piece, x, its y, the aim height px]`, in the hand record's own frame.
const SHOTS := [
	["side_barrier_0", -205.0, -280.0, 12.0],
	["side_fence", -205.0, -308.0, 45.0],
	["booth", 192.0, -305.0, 30.0],
	["motor_post_in", -171.0, -280.0, 20.0],
	["gate_fence", 267.0, -300.0, 30.0],
]


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's still hardware stops rounds and nothing moves or opens it",
		"description": "Rounds stop on barriers, fence, booth and posts; a blast moves none of "
			+ "them; none is a door, pushable or interactable; fighters get no prompt.",
		"tags": ["checkpoint", "objects", "barrier", "fence", "bullet", "blast"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.actor(&"invader", &"puppet", Maps.at(-200, 400),
			{ "faction": Factions.INVADER, "start_slot": 3 })
	s.actor(&"behind", &"puppet", Maps.at(0, 500),
			{ "faction": Factions.CIVILIAN, "health:maximum": 100.0 })
	s.actor(&"driver", &"puppet", Maps.at(PARKED.x + 300.0, PARKED.y),
			{ "faction": Factions.CIVILIAN })
	s.vehicle(&"car", &"car", Maps.at(PARKED.x, PARKED.y))


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	# The far end has its own tests; its sign stands on the pavement the car rams from.
	for node: Node in checkpoint.get_children():
		if node is CheckpointTunnelPiece:
			node.free()
	var solids := {}
	var poses := {}
	for node: Node in checkpoint.find_children("*", "Node2D", true, false):
		if node is CheckpointSolid:
			solids[String(node.name)] = node
			poses[node] = TwinSpace.twin_for(node).global_transform
	for shot: Array in SHOTS:
		if not t.require(solids.has(shot[0]), "there is a %s" % shot[0]):
			return
		await _fire(t, solids[shot[0]], shot)
	await _by_blast(t)
	await _by_ram(t, solids)
	await _no_prompt(t)
	for solid: Node2D in solids.values():
		var name_of := String(solid.name)
		t.check(not solid.is_in_group(&"doors"), "%s is no door" % name_of)
		t.check(not solid.has_method(&"get_interactions"), "%s offers no interaction" % name_of)
		t.check(not solid.has_method(&"apply_impulse"), "%s is no pushable" % name_of)
		t.check(TwinSpace.twin_for(solid).global_transform.is_equal_approx(poses[solid]),
			"%s has not moved" % name_of)
	for name_of: String in ["booth", "side_barrier_0"]:
		t.check(not solids[name_of].get_surface()["transparent"], "%s hides" % name_of)
	for name_of: String in ["side_fence", "gate_fence"]:
		t.check(solids[name_of].get_surface()["transparent"], "%s is seen through" % name_of)


## One round at `piece`: it strikes it, and the man behind is not hurt.
func _fire(t: TestContext, piece: Node, shot: Array) -> void:
	var puppet := t.puppet(&"invader")
	var shooter := t.actor(&"invader") as Node2D
	var behind := t.actor(&"behind") as Node2D
	shooter.global_position = Maps.at(shot[1], shot[2] + 100.0)
	behind.global_position = Maps.at(shot[1], shot[2] - 60.0)
	await t.frames(3)
	puppet.aim_at(Maps.at(shot[1], shot[2]), shot[3])
	await t.seconds(0.6)
	var health: float = behind.health.current
	var since := t.events.size()
	puppet.shoot()
	await t.seconds(0.5)
	var struck := t.events.slice(since).filter(
		func(e): return e["topic"] == &"hit" and e["data"]["victim"] == piece
	)
	t.check(not struck.is_empty(), "the round strikes %s" % shot[0])
	t.expect_near(behind.health.current, health, 0.001, "and stops on %s" % shot[0])


## Frag blasts in among the pieces.
func _by_blast(t: TestContext) -> void:
	(t.actor(&"invader") as Node2D).global_position = Maps.at(-200, 400)
	(t.actor(&"behind") as Node2D).global_position = Maps.at(0, 500)
	var spec := GrenadeConfig.blast_spec(&"frag")
	for point: Vector2 in [Vector2(-200, -275), Vector2(160, -260)]:
		Explosion.frag(Maps.at(point.x, point.y), t.world.house, null, spec)
		await t.seconds(1.0)


## A car driven up into the booth, which juts furthest into the city, stops with its nose on it.
func _by_ram(t: TestContext, solids: Dictionary) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the driver gets in"
	):
		return
	await VehicleRide.move_vehicle(t, car, Maps.at(192, -40), -PI * 0.5)
	var puppet := t.puppet(&"driver")
	puppet.drive(1.0, 0.0, false)
	await t.seconds(2.5)
	puppet.drive(0.0, 0.0, false)
	await t.seconds(0.5)
	# the booth is 80 px long, the car 220
	var face: float = (solids["booth"] as Node2D).global_position.y + 40.0
	var short: float = car.global_position.y - 110.0 - face
	t.check(absf(short) < 8.0, "the car stops against the booth (%.1f px short)" % short)


## A fighter right beside each kind of piece gets no prompt.
func _no_prompt(t: TestContext) -> void:
	var invader := t.actor(&"invader") as Node2D
	for spot: Vector2 in [
		Vector2(-200, -265), Vector2(150, -270), Vector2(195, -240), Vector2(-20, -290),
	]:
		invader.global_position = Maps.at(spot.x, spot.y)
		t.puppet(&"invader").aim_at(Maps.at(spot.x, spot.y - 40.0))
		await t.frames(3)
		t.check(invader.use.interact_target().is_empty(), "no prompt at %v" % spot)
