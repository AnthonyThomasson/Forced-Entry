extends GameTest
## The targets debug overlay (AI debug, `scenes/ai/debug/targets_debug.gd`) draws a destination
## wherever the combat read-out gives one, whatever the running primitive is called, so a new
## primitive that walks somewhere is painted with no edit to the overlay; a read-out with none is
## painted none. It reads a fake controller, answering fixed data.

## A primitive no module is named after.
const NEW := &"juggle"


func describe() -> Dictionary:
	return {
		"name": "The targets overlay draws the destination it is given",
		"description": "A primitive the overlay has never heard of, reading out a destination, "
			+ "has it drawn; one reading out none, even a move, has nothing drawn there.",
		"tags": ["ai", "debug", "overlay"],
		"timeout": 6.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	var body := Body.new()
	var brain := Brain.new()
	brain.name = "GoalController"
	body.add_child(brain)
	var overlay: Node2D = load("res://scenes/ai/debug/targets_debug.gd").new()
	overlay.set("show_targets", true)
	body.add_child(overlay)
	t.world.add_child(body)
	body.global_position = Vector2(200, 250)

	brain.read_out(NEW, Vector2(600, 250))
	await t.frames(3)
	var drawn: PackedStringArray = overlay.call("drawn_texts")
	t.check(drawn.has("→ destination"), "a new primitive's destination is drawn (%s)" % drawn)

	brain.read_out(&"move", null)
	await t.frames(3)
	drawn = overlay.call("drawn_texts")
	t.expect_eq(drawn.size(), 0, "with no destination read out, none is drawn")


## A stand-in for the NPC's body.
class Body extends Node2D:
	var health := CharacterHealth.new(self)


## A stand-in for the NPC's controller: the two getters the overlay reads.
class Brain extends Node:
	var _combat := {}

	## Answer as running `primitive`, going to `to` (null: nowhere).
	func read_out(primitive: StringName, to: Variant) -> void:
		_combat = {
			"primitive": primitive, "requested_point": to, "point": to, "arrived": false,
			"arrive_room": "", "reachable": true, "object_pos": null, "watch_pos": null,
		}

	func debug_combat() -> Dictionary:
		return _combat

	func debug_memory() -> Dictionary:
		return {}
