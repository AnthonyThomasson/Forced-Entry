extends GameTest
## Issue #346 rule 10, the 3D view's side: a vehicle at rest is not walked by its mesh each frame it
## shows (its doors and wheel roll cannot change), yet everything that can change a car still
## reaches the mesh, through a real carrier: its first frame shown and its return after not being
## shown (hidden, as the player's view hides what it does not see; each with a change made
## meanwhile), a door opening and closing, a dent, steering and the tail lamps set on a resting car,
## boarding, and a shove (where it is and how its wheels have turned). Nothing repaints a standing
## vehicle, so there is no paint change to follow; its mesh gives no camera reach, so the camera
## skips none.

const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const CAR_AT := Vector2(600, 450)
## A leaf angle no door of the test has: planted behind the rig's back, walking the doors would
## write the door's own over it.
const STALE := 9.0
## The shove, an impulse that rolls a car well over its stop speed.
const SHOVE := 60_000.0


func describe() -> Dictionary:
	return {
		"name": "A resting vehicle's mesh is left alone and misses nothing",
		"description": "At rest a car's mesh does not walk its doors; a door, a dent, steering, "
			+ "lamps, boarding, a shove, first sight and being shown again all reach it.",
		"tags": ["vehicle", "car", "mirror", "3d", "sleep", "perf"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 2400, 900), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	s.vehicle(&"car", &"car", CAR_AT)
	s.actor(&"rider", &"puppet", Vector2(150, 100))
	s.set_static(RenderConfig, &"unit", 1.0)
	s.von_script([])


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	await t.seconds(0.5)
	if not t.require(
		car != null and not car.is_physics_processing(),
		"premise: the car is at rest",
	):
		return
	var carrier := _carrier(t, car)
	await _first_sight(t, car, carrier)
	var rig := carrier.mesh_of(car) as VehicleMeshRig
	await _left_alone(t, rig)
	await _door_and_dent(t, car, rig)
	await _wheel_and_lamps(t, car, rig)
	await _back_in_sight(t, car, rig)
	await _boarding(t, car, rig)
	await _shove(t, car, rig)


## A carrier of the world, taking the car up while it is hidden.
func _carrier(t: TestContext, car: Node2D) -> MeshCarrier:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var carrier := MeshCarrier.new()
	VehicleMeshes.register(carrier.registry)
	view.add_child(carrier)
	car.visible = false
	carrier.carry(t.world)
	return carrier


func _leaf(rig: VehicleMeshRig, door: StringName = &"front_left") -> float:
	return rig.doors[door]["angle"]


## Wait until `car` is at rest again, then two frames for the carrier to look.
func _rests(t: TestContext, car: Node2D) -> void:
	await t.frames(3)
	await t.until(func() -> bool: return not car.is_physics_processing(), 12.0)
	await t.frames(2)


## Opened while hidden, and only then shown for the first time.
func _first_sight(t: TestContext, car: Node2D, carrier: MeshCarrier) -> void:
	await t.frames(3)
	var door: Variant = car.cabin.door(&"front_left")
	door.open()
	await t.until(func() -> bool: return door.is_open(), 3.0)
	await _rests(t, car)
	var rig := carrier.mesh_of(car) as VehicleMeshRig
	t.expect_near(_leaf(rig), 0.0, 0.0001, "premise: hidden, its mesh was never posed")
	car.visible = true
	await t.frames(2)
	t.expect_near(_leaf(rig), door.angle(), 0.0001, "on first sight the open door shows")


func _left_alone(t: TestContext, rig: VehicleMeshRig) -> void:
	var was := _leaf(rig)
	rig.doors[&"front_left"]["angle"] = STALE
	await t.frames(5)
	t.expect_eq(_leaf(rig), STALE, "at rest its doors are not walked again")
	rig.doors[&"front_left"]["angle"] = was


func _door_and_dent(t: TestContext, car: Node2D, rig: VehicleMeshRig) -> void:
	car.cabin.door(&"front_left").close()
	await _rests(t, car)
	t.expect_near(_leaf(rig), 0.0, 0.0001, "a door closing shows to its last position")
	var door: Variant = car.cabin.door(&"front_right")
	door.open()
	await _rests(t, car)
	t.expect_near(_leaf(rig, &"front_right"), door.angle(), 0.0001, "and a door opening")
	door.close()
	await _rests(t, car)
	var hit := HitInfo.new()
	hit.position = car.to_global(Vector2(60.0, 55.0))
	hit.normal = Vector2.DOWN
	hit.direction = Vector2.UP
	hit.damage = 20.0
	car.take_hit(hit)
	await _rests(t, car)
	t.check(not car.hit_marks().is_empty(), "premise: the round dented it")
	t.expect_eq(rig.patches.size(), car.hit_marks().size(), "a dent shows")


## Set on a car that stays asleep, so nothing wakes it.
func _wheel_and_lamps(t: TestContext, car: Node2D, rig: VehicleMeshRig) -> void:
	await _rests(t, car)
	car.drive.wheel_angle = 0.5
	await t.frames(2)
	t.check(not car.is_physics_processing(), "premise: still asleep")
	t.expect_near(rig.front[0].rotation.y, -0.5, 0.001, "steering shows on a resting car")
	car.drive.braking = true
	await t.frames(2)
	var glow: Color = rig.tail.get_instance_shader_parameter(&"emissive")
	t.check(glow.a > 0.5, "and the tail lamps")
	car.drive.braking = false
	car.drive.wheel_angle = 0.0
	await t.frames(2)


func _back_in_sight(t: TestContext, car: Node2D, rig: VehicleMeshRig) -> void:
	car.visible = false
	await t.frames(2)
	var door: Variant = car.cabin.door(&"front_right")
	door.open()
	await t.until(func() -> bool: return door.is_open(), 3.0)
	await _rests(t, car)
	t.expect_near(_leaf(rig, &"front_right"), 0.0, 0.0001, "premise: hidden, it was not posed")
	car.visible = true
	await t.frames(2)
	t.expect_near(
		_leaf(rig, &"front_right"), door.angle(), 0.0001, "shown again, the open door shows",
	)
	door.close()
	await _rests(t, car)


func _boarding(t: TestContext, car: Node2D, rig: VehicleMeshRig) -> void:
	var widest := [0.0]
	var watch := func() -> void: widest[0] = maxf(widest[0], absf(_leaf(rig, &"rear_left")))
	t.world.get_tree().process_frame.connect(watch)
	var aboard := await VehicleRide.board_by(t, &"rider", car, &"rear_left")
	await _rests(t, car)
	t.world.get_tree().process_frame.disconnect(watch)
	if not t.require(aboard, "premise: the rider boards"):
		return
	t.check(widest[0] > 1.0, "boarding swings the mesh's door open (%.2f)" % widest[0])
	t.expect_near(_leaf(rig, &"rear_left"), 0.0, 0.0001, "and shut behind the rider")


func _shove(t: TestContext, car: Node2D, rig: VehicleMeshRig) -> void:
	await _rests(t, car)
	var from := car.global_position
	var turned: Vector3 = rig.wheels[0].rotation
	Knockback.push(car, Vector2(SHOVE, 0.0))
	await _rests(t, car)
	t.require(car.global_position.distance_to(from) > 5.0, "premise: it rolled")
	var at := rig.global_position
	t.expect_near(at.x, car.global_position.x, 1.0, "the mesh stands where the car does (x)")
	t.expect_near(at.z, car.global_position.y, 1.0, "the mesh stands where the car does (z)")
	t.check(not rig.wheels[0].rotation.is_equal_approx(turned), "and its wheels have rolled")
