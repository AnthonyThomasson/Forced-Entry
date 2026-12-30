extends GameTest
## #345, docs/civilians.md CV18: a civilian leaves in the frame it takes a step an NPC hears. A
## joiner ticks after the NPCs, so the step is heeded on the NPC's next tick, when the civilian is
## gone: nothing comes of it, and no error (a logged one fails the test).

## Where the civilian stands, in earshot of the listener.
const AT := Vector2(500, 200)


func describe() -> Dictionary:
	return {
		"name": "A civilian that leaves as an NPC hears it step is no error",
		"description": "A civilian beside a defender steps and leaves at once.",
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
	var brain := t.controller(&"listener")
	await t.seconds(1.0)
	var heard := { "queued": false }
	var step_and_leave := func() -> void:
		# The footfall a walking character posts (interface 10).
		EventBus.post(&"footfall", {
			"position": walker.global_position, "foot": 0, "speed": 40.0, "running": false,
			"character": walker, "crouched": false,
		})
		heard["queued"] = brain._comms.event_queue.any(
			func(event: Array) -> bool: return event[1].get("character") == walker,
		)
		crowd.leave(walker)
	# At the frame's end, after every node has ticked.
	step_and_leave.call_deferred()
	await t.seconds(0.5)
	t.require(heard["queued"], "premise: the defender queued the step, to heed it later")
	t.check(not is_instance_valid(walker), "it is gone")
	t.check(crowd.civilians.is_empty(), "and off the list")
