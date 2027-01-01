extends GameTest
## V13 meets #346 rule 6: NPCs walk round a car or van left across a kerb or on a sidewalk. Each
## hall has its own street, a car or van resting on it across the lane of an NPC advancing on a far
## hostile: each goes round, without stalling against it or shoving it.

const Walk := preload("res://tests/_ai/npc_round_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## The halls lie far from the origin, where only the slabs laid in them hold a wheel.
const AT := Vector2(6000, 6000)
const HALL := Vector2(1600, 500)
## Where in its hall each vehicle stands, the NPC starts and the hostile waits, and how far along
## an NPC is past the vehicle.
const VEHICLE_AT := Vector2(700, 250)
const NPC_X := 150.0
const HOSTILE_X := 1500.0
const PAST_X := 950.0
## Each hall: its vehicle, whether it lies across a kerb (else on the sidewalk), the NPC's side and
## the hostile's.
const HALLS := [
	[&"car", true, &"defender", &"invader"],
	[&"van", true, &"invader", &"household"],
	[&"car", false, &"invader", &"household"],
	[&"van", false, &"defender", &"invader"],
]


func describe() -> Dictionary:
	return {
		"name": "NPCs walk round a car left on a kerb or a sidewalk",
		"description": "Defenders and invaders advance on far hostiles with cars and vans resting "
			+ "across a kerb or on a sidewalk in their way: each goes round.",
		"tags": ["ai", "navigation", "vehicle", "kerb", "scripted"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	# Halls with no way between, so each pair sees only itself; no floor but the street's.
	var rooms: Array = []
	for i in HALLS.size():
		rooms.append({ "key": "hall%d" % i, "type": "living_room", "rect": _hall(i), "floor": "" })
	s.layout(rooms)
	s.von_script([{ "pick": "combat" }, { "pick": "advance" }])
	s.switch(&"nav.rebake", true)
	s.switch(&"ai.callouts", false)
	for i in HALLS.size():
		var lane := _hall(i).position.y + VEHICLE_AT.y
		# parked on the ground near the origin until the street is laid
		s.vehicle(_id("v", i), HALLS[i][0], Vector2(-700 + 300 * i, -700), PI / 2.0)
		s.actor(_id("npc", i), HALLS[i][2], Vector2(AT.x + NPC_X, lane))
		s.actor(
			_id("foe", i),
			&"puppet",
			Vector2(AT.x + HOSTILE_X, lane),
			{ "faction": HALLS[i][3], "health:maximum": 1.0e6 },
		)


func run(t: TestContext) -> void:
	for i in HALLS.size():
		_lay(t, i)
	await t.frames(3)
	var walks: Array = []
	for i in HALLS.size():
		var v := t.vehicle(_id("v", i)) as Node2D
		await VehicleRide.move_vehicle(t, v, _hall(i).position + VEHICLE_AT, PI / 2.0)
	for i in HALLS.size():
		walks.append(Walk.new(t, _id("npc", i), _id("v", i), AT.x + PAST_X))
	var start := t.time
	while t.time - start < 30.0 and walks.any(func(w: Walk) -> bool: return not w.past()):
		await t.frames(1)
		for walk: Walk in walks:
			walk.sample()
	for i in HALLS.size():
		walks[i].check(t)
		_check_rest(t, i)


func _id(what: String, i: int) -> StringName:
	return StringName("%s%d" % [what, i])


func _hall(i: int) -> Rect2:
	return Rect2(AT + Vector2(0, HALL.y * i), HALL)


## The hall's street: all pavement, or pavement up to a kerb along its middle and road past it.
func _lay(t: TestContext, i: int) -> void:
	var hall := _hall(i)
	if not HALLS[i][1]:
		Street.lay(t, hall, "sidewalk", "Walk%d" % i)
		return
	var half := Vector2(hall.size.x, VEHICLE_AT.y)
	Street.lay(t, Rect2(hall.position, half), "sidewalk", "Walk%d" % i)
	Street.lay(t, Rect2(hall.position + Vector2(0, half.y), half), "asphalt", "Road%d" % i)


## The vehicle it went round rests where the case says, asleep.
func _check_rest(t: TestContext, i: int) -> void:
	var v := t.vehicle(_id("v", i)) as Node2D
	var kerb := _hall(i).position.y + VEHICLE_AT.y
	var floors := Street.floors_under(
		v, func(p: Vector2) -> bool: return not HALLS[i][1] or p.y < kerb)
	var as_said := (floors.has(Street.ROAD) and floors.has(Street.PAVEMENT) if HALLS[i][1]
			else floors.all(func(f: float) -> bool: return f == Street.PAVEMENT))
	t.check(as_said and Street.asleep(v), "hall %d's %s rests there asleep" % [i, HALLS[i][0]])
