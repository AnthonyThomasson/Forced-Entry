extends GameTest
## Ticket #344: a checkpoint gives seven lights, three of its hardware at the arm (the booth and
## the two arm lamps) and four of its far end (two floodlights, the tube, the sign), and with three
## or with eight checkpoints in a district all seven are on for a view of it, under the cap.

const Probe := preload("res://tests/_lighting/lighting_3d_probe.gd")
const District := preload("res://tests/_worldgen/district_probe.gd")
const SEED := 2
const EACH := 7
## The height (px) of the ground a view at half zoom shows, and where it looks (own frame).
const VIEW_PX := 1296.0
const LOOKS_AT := Vector2(0.0, -430.0)


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's seven lights are on under the cap with three or eight checkpoints",
		"description": "In a district with three and with eight checkpoints each gives seven "
			+ "lights and a view of it keeps every one on, no light in view being dropped.",
		"tags": ["checkpoint", "lighting", "3d"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.switch(&"lighting.enabled", true)
	s.set_static(RenderConfig, &"unit", 1.0)
	s.set_static(WorldGenCheckpointConfig, &"count", 3)


func run(t: TestContext) -> void:
	for count: int in [3, 8]:
		StaticLedger.override(WorldGenCheckpointConfig, &"count", count)
		await _check_count(t, count)


func _check_count(t: TestContext, count: int) -> void:
	var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
	await t.frames(3)
	var built := district.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is Checkpoint
	)
	t.expect_eq(built.size(), count, "%d checkpoints are built" % count)
	var looking := { "at": Vector2.ZERO }
	var lighting := Probe.light(
		t, [], func() -> Vector2: return looking["at"], VIEW_PX, district
	)
	if lighting == null:
		return
	for checkpoint: Checkpoint in built:
		var name := "%d checkpoints, place %d" % [count, checkpoint.record["place"]]
		looking["at"] = (checkpoint.record["frame"] as Transform2D) * LOOKS_AT
		lighting.choose(true)
		var own: Array = []
		for piece in checkpoint.get_children():
			own.append_array(Probe.lights_of(lighting, piece))
		t.expect_eq(own.size(), EACH, "%s: seven lights" % name)
		var dark := own.filter(func(l: OmniLight3D) -> bool: return not l.visible)
		t.check(dark.is_empty(), "%s: every one is on (%d off)" % [name, dark.size()])
		t.check(
			lighting.in_view_count() <= LightingCostConfig.max_lights,
			"%s: the view's lights are under the cap (%d)" % [name, lighting.in_view_count()],
		)
	lighting.get_parent().queue_free()
	district.queue_free()
	await t.frames(2)
