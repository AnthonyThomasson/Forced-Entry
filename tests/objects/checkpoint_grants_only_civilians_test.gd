extends GameTest
## Ticket #344 rule 6: a request names its requester. The gate opens only for a living civilian, an
## arm only for a vehicle a living civilian drives with no fighter aboard. Every other request, null
## included, is refused and changes nothing.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where the cars wait, in the own frame: wholly this side of the line (no fighter may board one on
## it), two abreast, a row apart.
const EMPTY := Vector2(-90, -100)
const FIGHTERS := Vector2(90, -100)
const MIXED := Vector2(-90, 160)
const RIDDEN := Vector2(90, 160)
const CIVIL := Vector2(-90, 450)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint opens only for civilians",
		"description": "The player, a defender, an invader, a dead civilian, null and cars "
			+ "empty, fighter-driven or carrying a fighter are refused; a civilian and a "
			+ "civilian-driven car, a civilian beside them, are granted.",
		"tags": ["checkpoint", "objects", "arm", "gate"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	for car: Array in [
		[&"empty", EMPTY], [&"fighters", FIGHTERS], [&"mixed", MIXED], [&"ridden", RIDDEN],
		[&"civil", CIVIL],
	]:
		s.vehicle(car[0], &"car", Maps.at(car[1].x, car[1].y), -PI * 0.5)
	s.actor(&"player", &"puppet", Maps.at(200, 640))
	s.actor(&"defender", &"puppet", Maps.at(120, 640), { "faction": Factions.HOUSEHOLD })
	s.actor(&"invader", &"puppet", Maps.at(40, 640), { "faction": Factions.INVADER })
	for civilian: Array in [
		[&"civ", -40], [&"dead", -90], [&"driver1", -120], [&"rider1", -150], [&"driver2", -180],
		[&"rider2", -200],
	]:
		s.actor(civilian[0], &"puppet", Maps.at(civilian[1], 640), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	# Who sits where: a fighter at the wheel; a civilian driving a defender about; a car with
	# only an invader aboard, in a back seat; a civilian driving a civilian.
	var seats := [
		[&"invader", &"fighters", &"front_left", &"driver"],
		[&"driver1", &"mixed", &"front_left", &"driver"],
		[&"defender", &"mixed", &"front_right", &"passenger"],
		[&"player", &"ridden", &"rear_left", &"rear_left"],
		[&"driver2", &"civil", &"front_left", &"driver"],
		[&"rider2", &"civil", &"front_right", &"passenger"],
	]
	for seat: Array in seats:
		var car := t.vehicle(seat[1]) as Node2D
		if not t.require(
				await VehicleRide.board_by(t, seat[0], car, seat[2])
					and Maps.holder(car, seat[3]) == t.actor(seat[0]),
				"%s takes the %s seat of the %s car" % [seat[0], seat[3], seat[1]],
		):
			return
	var dead := t.actor(&"dead")
	dead.health.take_damage(1.0e6)
	await t.frames(2)
	await _refused(t, checkpoint, dead)
	await _granted(t, checkpoint)


## Nothing the brief names may open anything, and a refusal changes nothing.
func _refused(t: TestContext, checkpoint: Checkpoint, dead: Node) -> void:
	var since := t.events.size()
	var gate: Node2D = checkpoint.gate
	var refused_at_gate := {
		"the player": t.actor(&"player"), "a defender": t.actor(&"defender"),
		"an invader": t.actor(&"invader"), "a dead civilian": dead, "null": null,
		"a civilian's car": t.vehicle(&"civil"),
	}
	for who: String in refused_at_gate:
		t.check(not gate.request_open(refused_at_gate[who]), "the gate refuses %s" % who)
	var refused_at_arm := {
		"the player": t.actor(&"player"), "a defender": t.actor(&"defender"),
		"an invader": t.actor(&"invader"), "a civilian on foot": t.actor(&"civ"), "null": null,
		"an empty car": t.vehicle(&"empty"), "an invader's car": t.vehicle(&"fighters"),
		"a civilian driving a defender": t.vehicle(&"mixed"),
		"the player in a back seat": t.vehicle(&"ridden"),
	}
	for arm: Node2D in [checkpoint.arm_in, checkpoint.arm_out]:
		for who: String in refused_at_arm:
			t.check(
				not arm.request_open(refused_at_arm[who]), "%s refuses %s" % [arm.name, who]
			)
	await t.seconds(1.2)
	for part: Node2D in [checkpoint.gate, checkpoint.arm_in, checkpoint.arm_out]:
		t.expect_near(part.open_amount(), 0.0, 0.001, "%s is still shut" % part.name)
	t.expect_eq(
		t.events.slice(since).filter(func(e): return e["topic"] == &"checkpoint").size(),
		0,
		"a refused request posts nothing",
	)


## A civilian opens the gate, a civilian-driven car both arms, and no refusal shuts them.
func _granted(t: TestContext, checkpoint: Checkpoint) -> void:
	var gate: Node2D = checkpoint.gate
	t.check(gate.request_open(t.actor(&"civ")), "the gate grants a civilian")
	var car: Node = t.vehicle(&"civil")
	t.check(checkpoint.arm_in.request_open(car), "the in arm grants a civilian's car")
	t.check(checkpoint.arm_out.request_open(car), "the out arm grants a civilian's car")
	await t.seconds(1.2)
	for part: Node2D in [checkpoint.gate, checkpoint.arm_in, checkpoint.arm_out]:
		t.check(part.is_open(), "%s is open for the civilian" % part.name)
	# a refusal while open leaves it open
	t.check(not gate.request_open(t.actor(&"invader")), "the open gate still refuses an invader")
	await t.seconds(0.2)
	t.check(gate.is_open(), "and stays open")
