extends GameTest
## Ticket #360 with #344's unseen line (`docs/checkpoints.md` CP18, `docs/vehicles.md` V13): a car
## and a van at their top speed, empty or with a fighter at the wheel, stop at the line however
## raised they reach it: up onto a kerb or down off one, over a dead body or a fallen door, shoved
## by a blast, and far higher than the game can throw one. A vehicle the game raised stays wholly
## below the line's top, and none gets through. A civilian's car passes over the same kerb and body.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const TOP := { &"car": 1280.0, &"van": 880.0 }
const ROOF := { &"car": 60.0, &"van": 78.0 }
## The spec's line, own y: 32 px deep about `Maps.LINE_Y`, 200 px high.
const CITY_FACE := Maps.LINE_Y + 16.0
const FAR_FACE := Maps.LINE_Y - 16.0
const LINE_TOP := 200.0
## How deep a vehicle at rest against the line may sit in it.
const TOUCH := 6.0
## How far (px) short of the line a vehicle's nose starts.
const RUN_UP := 320.0
## The lanes, own x, all clear of the barriers and the sign's posts: bare, with a body under the
## left wheels, with a fallen door under the right.
const BARE := 105.0
const BODY_LANE := 70.0
const DOOR_LANE := -85.0
## Where the body and the door lie, own y.
const BUMP_Y := CITY_FACE + 130.0
## Where the door's hinge is for its leaf to fall under the door lane's right wheels, own x.
const DOOR_AT := -60.0
## The height (px) and rise (px/s) a vehicle is given to hop higher than anything in the game.
const HIGH := 170.0
const HOP := 300.0
## How high (px) a hop must take a vehicle to count as one: well under the 109 px that rise gains
## under gravity, and far over any kerb, body or door.
const HOPPED := 40.0
const PARK := Vector2(-90, 800)
const HOME := Vector2(-190, 950)


func describe() -> Dictionary:
	return {
		"name": "The unseen line stops raised and fast vehicles",
		"description": "A car and a van at top speed, empty or a fighter's, over a kerb, a body, "
			+ "a fallen door, shoved by a blast and hopping high, all stop at the unseen line.",
		"tags": [
			"checkpoint",
			"vehicle",
			"line",
			"3d",
			"suspension",
			"kerb",
			"body",
			"door",
			"blast",
		],
		"timeout": 150.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(PARK.x, PARK.y), -PI * 0.5)
	s.vehicle(&"van", &"van", Maps.at(PARK.x + 200.0, PARK.y), -PI * 0.5)
	s.actor(&"invader", &"puppet", Maps.at(HOME.x, HOME.y), { "faction": Factions.INVADER })
	s.actor(&"driver", &"puppet", Maps.at(HOME.x + 60.0, HOME.y), { "faction": Factions.CIVILIAN })
	s.actor(&"dead", &"puppet", Maps.at(-190, 880))


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var door := Bumps.hang_door(t, Maps.at(DOOR_AT, BUMP_Y), "Door")
	await t.frames(3)
	door.take_damage(10_000.0)
	var body := Maps.at(BODY_LANE - 50.0, BUMP_Y)
	if not await Bumps.lay_dead(t, [t.actor(&"dead")], [body]):
		return
	if not t.require(
			await t.until(func(): return Bumps.lies_flat(door), 8.0), "premise: the door falls"
	):
		return
	for kind: StringName in TOP:
		var car := t.vehicle(kind) as Node2D
		await _all(t, car, kind, "an empty %s" % kind)
		await VehicleRide.move_vehicle(t, car, Maps.at(PARK.x, PARK.y), -PI * 0.5)
		car.linear_velocity = Vector2.ZERO
		if not t.require(
				await VehicleRide.board_by(t, &"invader", car, &"front_left"),
				"the invader takes the %s's wheel" % kind,
		):
			return
		await _all(t, car, kind, "a fighter's %s" % kind)
		await _leave(t, car, &"invader")
		await _civilian(t, car, kind)


## Every way of reaching the line raised, by `car`.
func _all(t: TestContext, car: Node2D, kind: StringName, who: String) -> void:
	var across := Rect2(Maps.LEFT, 0.0, Maps.RIGHT - Maps.LEFT, 0.0)
	# up onto it before the line, and down off it before the line
	for row: Array in [["up a kerb", FAR_FACE - 40.0, CITY_FACE + 150.0],
			["off a kerb", CITY_FACE + 150.0, CITY_FACE + 800.0]]:
		var rect := Rect2(across.position.x, row[1], across.size.x, float(row[2]) - float(row[1]))
		var kerb := Street.raise(
			t,
			Rect2(Maps.at(rect.position.x, rect.position.y), rect.size),
			3.0,
		)
		await _into(t, car, kind, "%s %s" % [who, row[0]], { "x": BARE, "felt": 3.0 })
		kerb.queue_free()
		await t.frames(2)
	await _into(t, car, kind, "%s over a body" % who, { "x": BODY_LANE, "felt": 5.8 })
	await _into(t, car, kind, "%s over a fallen door" % who, { "x": DOOR_LANE, "felt": 5.8 })
	await _into(t, car, kind, "%s shoved by a blast" % who, { "x": BARE, "blast": true })
	await _into(t, car, kind, "%s hopping" % who, { "x": BARE, "hop": HOP })
	await _into(t, car, kind, "%s flying high" % who, { "x": BARE, "high": HIGH })


## `car` set at top speed for the line, `how` `{ x (own), felt (px, the rise its wheels must meet),
## blast, hop (px/s up), high (px up) }`.
func _into(t: TestContext, car: Node2D, kind: StringName, what: String, how: Dictionary) -> void:
	var half: Vector2 = Street.OUTLINE[kind][0]
	await VehicleRide.move_vehicle(
		t, car, Maps.at(how["x"], CITY_FACE + half.x + RUN_UP), -PI * 0.5
	)
	car.linear_velocity = Vector2.ZERO
	await t.frames(20)
	var lead := TwinSpace.leader_of(car) as RigidBody3D
	if how.has("high"):
		lead.global_position.y = float(how["high"]) * RenderConfig.unit
	car.linear_velocity = Maps.dir(0, -float(TOP[kind]))
	if how.has("hop"):
		lead.linear_velocity.y = float(how["hop"]) * RenderConfig.unit
	var driven := car.driver() != null
	if driven:
		t.puppet(&"invader").drive(1.0, 0.0, false)
	var seen := await _watch(t, car, kind, how)
	if driven:
		t.puppet(&"invader").drive(0.0, 0.0, false)
	var end := _far_point(car, kind)
	t.check(seen["nose"] <= CITY_FACE + 30.0, "%s reaches the line (%.1f)" % [what, seen["nose"]])
	t.check(seen["nose"] >= FAR_FACE, "%s never gets through it (%.1f)" % [what, seen["nose"]])
	t.check(end >= CITY_FACE - TOUCH, "%s ends this side of it (%.1f)" % [what, end])
	if how.has("felt"):
		t.check(
			seen["felt"] >= float(how["felt"]) - 0.1,
			"%s: raised by %.1f" % [what, seen["felt"]],
		)
	if how.has("blast"):
		t.check(
			seen["speed"] > float(TOP[kind]) + 5.0,
			"%s: sped on (%.0f)" % [what, seen["speed"]],
		)
	if how.has("hop"):
		t.check(seen["height"] > HOPPED, "%s: hopped (%.1f)" % [what, seen["height"]])
	if how.has("high"):
		t.check(seen["up"] > HIGH - 40.0, "%s: high up at the line (%.1f)" % [what, seen["up"]])
		t.check(seen["height"] < LINE_TOP, "%s: its underside below the line's top" % what)
	else:
		var top: float = seen["height"] + float(ROOF[kind])
		t.check(top < LINE_TOP, "%s: wholly below the line's top (%.1f)" % [what, top])


## Watch `car` run into the line: `{ nose (its furthest point's least own y), height (px, the most
## its body rose), up (px, how far it was risen as its nose reached the line), felt (px, the most a
## wheel was raised over the arena floor), speed (its most) }`.
func _watch(t: TestContext, car: Node2D, kind: StringName, how: Dictionary) -> Dictionary:
	var seen := { "nose": INF, "height": 0.0, "up": 0.0, "felt": 0.0, "speed": 0.0 }
	var blasted := false
	for frame in 90:
		if how.has("blast") and frame == 2 and not blasted:
			blasted = true
			var spec := GrenadeConfig.blast_spec(&"frag")
			spec.fragments.count = 0
			var behind := car.global_position + Maps.dir(0, 1) * 170.0
			Explosion.frag(behind, t.world.house, null, spec)
		await t.frames(1)
		var far := _far_point(car, kind)
		if far <= CITY_FACE + 30.0 and seen["nose"] > CITY_FACE + 30.0:
			seen["up"] = Street.height(car)
		seen["nose"] = minf(seen["nose"], far)
		seen["height"] = maxf(seen["height"], Street.height(car))
		seen["speed"] = maxf(seen["speed"], car.speed())
		for felt: float in Bumps.felt(car):
			seen["felt"] = maxf(seen["felt"], felt)
	return seen


## A civilian at the wheel drives through, up a kerb at the line and over the body.
func _civilian(t: TestContext, car: Node2D, kind: StringName) -> void:
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"),
			"the civilian takes the %s's wheel" % kind,
	):
		return
	var kerb := Street.raise(
		t, Rect2(Maps.at(Maps.LEFT, FAR_FACE - 20.0), Vector2(Maps.RIGHT - Maps.LEFT, 60.0)), 3.0
	)
	await VehicleRide.move_vehicle(t, car, Maps.at(BODY_LANE, CITY_FACE + 250.0), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	t.puppet(&"driver").drive(0.6, 0.0, false)
	var through := await t.until(func(): return _far_point(car, kind) < FAR_FACE - 20.0, 3.0)
	t.puppet(&"driver").drive(0.0, 0.0, false)
	t.check(through, "a civilian's %s passes (%.1f)" % [kind, _far_point(car, kind)])
	await _into_the_shut_arm(t, car, kind)
	kerb.queue_free()
	car.linear_velocity = Vector2.ZERO
	await _leave(t, car, &"driver")


## The shut arm holds the same civilian's `kind` at top speed, up the kerb and over the body: the
## boom is not ridden over.
func _into_the_shut_arm(t: TestContext, car: Node2D, kind: StringName) -> void:
	var from := Maps.at(BODY_LANE, CITY_FACE + 130.0 + Street.OUTLINE[kind][0].x)
	await VehicleRide.move_vehicle(t, car, from, -PI * 0.5)
	car.linear_velocity = Maps.dir(0, -float(TOP[kind]))
	var seen := await _watch(t, car, kind, {})
	var nose: float = seen["nose"]
	t.check(nose <= Maps.ARM_Y + 10.0, "a civilian's %s reaches the shut arm (%.1f)" % [kind, nose])
	t.check(nose >= Maps.ARM_Y - TOUCH, "and it does not get past it (%.1f)" % nose)
	t.check(seen["height"] < 9.0, "nor ride up on it (%.1f)" % seen["height"])


## `id` gets out of `car` away from the line, which is left parked.
func _leave(t: TestContext, car: Node2D, id: StringName) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(PARK.x, PARK.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	t.check(await VehicleRide.exit(t, id), "%s gets out" % id)
	await VehicleRide.place(t, id, Maps.at(HOME.x, HOME.y))
	# the car out of the van's way
	if car.kind == &"car":
		await VehicleRide.move_vehicle(t, car, Maps.at(PARK.x - 60.0, PARK.y - 150.0), 0.0)


## The own y of the point of `car`'s outline furthest out of the district (the least).
func _far_point(car: Node2D, kind: StringName) -> float:
	var own := Maps.frame().affine_inverse() * car.global_transform
	var least := INF
	for point in Street.outline(kind):
		least = minf(least, (own * point).y)
	return least
