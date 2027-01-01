extends GameTest
## Ticket #344: the lights of a checkpoint's arm hardware: the booth's warm window light and a
## signal lamp on each motor post, red while its arm is down or moving and green once it is up.
## Three lights of the hardware a checkpoint: no other piece of it gives one (the far end's four are
## `checkpoint_floodlights`'). The picked look's colours, by hand.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Probe := preload("res://tests/_lighting/lighting_3d_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const RED := Color(1.0, 0.16, 0.1)
const GREEN := Color(0.25, 1.0, 0.4)
const WINDOW := Color(1.0, 0.82, 0.48)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint lights its booth, and its arm lamps turn from red to green",
		"description": "The booth gives a warm light and each motor post a signal lamp, red "
			+ "with the arm down and green with it up, three lights in all.",
		"tags": ["checkpoint", "lighting", "arm"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(-75, 300), PI * 0.5)
	s.actor(&"driver", &"puppet", Maps.at(-75, 600), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	var checkpoint := await Maps.spawn(t)
	var lighting := Probe.light(t)
	if lighting == null:
		return
	await t.frames(2)
	var posts := [checkpoint.get_node("motor_post_in"), checkpoint.get_node("motor_post_out")]
	var booth := Probe.lights_of(lighting, checkpoint.get_node("booth"))
	if t.require(booth.size() == 1, "the booth gives a light (%d)" % booth.size()):
		t.check(booth[0].light_color.is_equal_approx(WINDOW), "a warm one")
	var given := 0
	for piece: Node in checkpoint.get_children():
		if not piece is CheckpointTunnelPiece:
			given += Probe.lights_of(lighting, piece).size()
	t.expect_eq(given, 3, "three lights in all")
	_check_lamps(t, lighting, posts, RED, "arm down")
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(arm.request_open(car), "%s opens" % arm.name)
	await t.seconds(0.4)
	_check_lamps(t, lighting, posts, RED, "arm moving")
	await t.seconds(0.9)
	_check_lamps(t, lighting, posts, GREEN, "arm up")
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		arm.request_close()
	await t.seconds(0.4)
	_check_lamps(t, lighting, posts, RED, "arm closing")


func _check_lamps(
	t: TestContext,
	lighting: WorldLighting3D,
	posts: Array,
	colour: Color,
	when: String,
) -> void:
	for post: Node in posts:
		var lights := Probe.lights_of(lighting, post)
		if t.require(lights.size() == 1, "%s: %s has its lamp's light" % [when, post.name]):
			t.check(lights[0].light_color.is_equal_approx(colour),
				"%s: %s shows %s, not %s" % [when, post.name, colour, lights[0].light_color])
