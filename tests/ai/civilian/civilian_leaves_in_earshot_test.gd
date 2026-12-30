extends GameTest
## #345, docs/civilians.md CV18: a civilian leaves in the frame it takes a step, or a round, that
## an NPC hears. A joiner ticks after the NPCs, so the event is heeded on the NPC's next tick, when
## the civilian is gone: nothing comes of it, and no error (a logged one fails the test).

## Where the civilian stands, in earshot of the listener.
const AT := Vector2(500, 200)


func describe() -> Dictionary:
	return {
		"name": "A civilian that leaves as an NPC hears it is no error",
		"description": "A civilian beside a defender steps, or is hit, and leaves at once.",
		"tags": ["ai", "civilian", "perception", "hearing"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 400))
	s.von_script([{ "pick": "stay" }])
	s.actor(&"listener", &"defender", AT - Vector2(100, 0), {
		"movement:speed": 0.0, "facing": Vector2.LEFT,
	})


func run(t: TestContext) -> void:
	var crowd: MatchCivilians = t.world.match_handle.crowd
	var walker: Node2D = crowd.join(AT)
	var struck: Node2D = crowd.join(AT + Vector2(0, 60))
	await t.seconds(1.0)
	var step_and_leave := func() -> void:
		# The footfall a walking character posts (interface 10).
		EventBus.post(&"footfall", {
			"position": walker.global_position, "foot": 0, "speed": 40.0, "running": false,
			"character": walker, "crouched": false,
		})
		crowd.leave(walker)
	var be_hit_and_leave := func() -> void:
		# The hit a round posts (interface 10).
		EventBus.post(&"hit", {
			"position": struck.global_position, "victim": struck, "direction": Vector2.RIGHT,
			"damage": 1.0, "attacker": null, "outcome": &"penetrate", "material": &"",
			"speed_factor": 1.0, "power": 1.0, "height": 40.0,
		})
		crowd.leave(struck)
	# At the frame's end, after every node has ticked.
	step_and_leave.call_deferred()
	await t.seconds(0.5)
	be_hit_and_leave.call_deferred()
	await t.seconds(0.5)
	t.check(not is_instance_valid(walker) and not is_instance_valid(struck), "both are gone")
	t.check(crowd.civilians.is_empty(), "and off the list")
