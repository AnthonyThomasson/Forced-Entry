extends GameTest
## Ticket #344 rule 7: a civilian's car never carries a fighter who is walking into the unseen line
## past it, creeping up behind more slowly than the walk: one fighter alone, or a column of them.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a body's centre stops: the line's city face and its radius; a car bearing on a body
## squeezes it a few px into that face.
const STOP_Y := -250.0 + 16.0 + 14.0
const SQUEEZE := 6.0
const LANE := 75.0
## Each fighter's place behind the one ahead.
const APART := 30.0
const COLUMN: Array[StringName] = [&"first", &"second", &"third", &"fourth", &"fifth"]
## The car's cases: how many of the column are ahead of it, the speed it holds (px/s) and whether
## they walk. A standing file of five is longer than a car follows a pile.
const CASES := [
	[1, 40.0, true], [1, 90.0, true], [1, 140.0, true], [3, 40.0, true], [3, 140.0, true],
	[5, 90.0, true], [5, 90.0, false],
]


func describe() -> Dictionary:
	return {
		"name": "A creeping car never carries a walking fighter past the unseen line",
		"description": "Fighters walk into the line, alone and in columns, and a civilian's car "
			+ "creeps up behind them; none ends past it.",
		"tags": ["checkpoint", "character", "line", "vehicle"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.switch(&"physics.debris", false)
	s.vehicle(&"car", &"car", Maps.at(LANE, 500), -PI * 0.5)
	for i in COLUMN.size():
		s.actor(
			COLUMN[i], &"puppet", _parked(i),
			{ "faction": Factions.INVADER, "health:maximum": 1.0e6 },
		)
	s.actor(&"driver", &"puppet", Maps.at(-150, 800), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left")
				and await t.until(func(): return car.driver() == t.actor(&"driver"), 3.0),
			"the civilian takes the wheel",
	):
		return
	for case: Array in CASES:
		await _creep(t, car, case[0], case[1], case[2])


## `count` fighters walk (or stand) at the line, and the car drives up behind them holding `speed`.
func _creep(t: TestContext, car: Node2D, count: int, speed: float, walking: bool) -> void:
	var rear := STOP_Y + 2.0 + APART * (count - 1)
	await VehicleRide.move_vehicle(t, car, Maps.at(LANE, rear + 14.0 + 110.0 + 40.0), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	for i in COLUMN.size():
		var at := Maps.at(LANE, STOP_Y + 2.0 + APART * i) if i < count else _parked(i)
		await VehicleRide.place(t, COLUMN[i], at)
		if i < count and walking:
			t.puppet(COLUMN[i]).walk(Maps.dir(0, -1))
	var furthest := [0.0]
	var sample := func() -> void:
		for i in count:
			furthest[0] = minf(furthest[0], _own(t.actor(COLUMN[i])).y)
	await VehicleRide.hold_speed(t, &"driver", car, VehicleRide.hold(speed, 0.0, 4.0), sample)
	var name := "%d %s, car at %.0f" % [count, "walking" if walking else "standing", speed]
	t.check(
		furthest[0] >= STOP_Y - SQUEEZE,
		"%s: none past the line (y %.0f)" % [name, furthest[0]],
	)
	var nose := _own(car).y - 110.0
	var rearmost := -INF
	for i in count:
		rearmost = maxf(rearmost, _own(t.actor(COLUMN[i])).y)
	t.check(nose < rearmost + 20.0, "%s: the car came up to them (nose at %.0f)" % [name, nose])
	for i in count:
		t.puppet(COLUMN[i]).stop()


## Where the `i`th fighter waits, out of the way.
func _parked(i: int) -> Vector2:
	return Maps.at(-190, 200.0 + 60.0 * i)


func _own(who: Node) -> Vector2:
	return Maps.frame().affine_inverse() * (who as Node2D).global_position
