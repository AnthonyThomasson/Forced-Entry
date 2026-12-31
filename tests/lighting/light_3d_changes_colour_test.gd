extends GameTest
## Ticket #344, interface 20: a piece whose light changes colour says `lights_changed`, and every
## light it gave reads its colour again.

const Probe := preload("res://tests/_lighting/lighting_3d_probe.gd")
const Stub := preload("res://tests/_lighting/two_lamp_stub.gd")


func describe() -> Dictionary:
	return {
		"name": "A piece's lights all change colour when it says so",
		"description": "A piece with two lights changes colour and back: both lights follow.",
		"tags": ["lighting", "3d", "colour"],
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 400, 300))


func run(t: TestContext) -> void:
	var piece := Stub.new()
	piece.position = Vector2(200, 150)
	t.world.add_child(piece)
	var lighting := Probe.light(t)
	if lighting == null:
		return
	await t.frames(2)
	for colour: Color in [Color.GREEN, Color.RED]:
		piece.turn(colour)
		await t.frames(2)
		var lights := Probe.lights_of(lighting, piece)
		t.expect_eq(lights.size(), 2, "the piece has its two lights")
		for light: OmniLight3D in lights:
			t.check(light.light_color.is_equal_approx(colour),
				"%s shows %s, not %s" % [light.name, colour, light.light_color])
