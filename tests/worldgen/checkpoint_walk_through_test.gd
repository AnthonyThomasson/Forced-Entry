extends GameTest
## Security checkpoints (#344), the way through a built one on foot, hardware and all: a civilian
## walks from `gate_out` to `gate_in` and back through the open gate, the booth on either side of
## the road. The vehicles' ways: `checkpoint_drive_through`, `checkpoint_drive_wide_roads`.

const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian walks through a built checkpoint",
		"description": "Through the open gate on foot, both ways, with all the hardware standing, "
			+ "at three checkpoints for each booth side.",
		"tags": ["worldgen", "district", "checkpoint", "gate"],
		"timeout": 200.0,
	}


func configure(s: TestSetup) -> void:
	Ways.declare(s, false)


func run(t: TestContext) -> void:
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := await Ways.generate(t)
		var built := Ways.standing(district)
		t.require(built.size() == 3, "side %d: %d checkpoints" % [side, built.size()])
		for checkpoint: Checkpoint in built:
			var at := "side %d, place %d" % [side, checkpoint.record["place"]]
			await Ways.walk_through(t, checkpoint, at)
		await Ways.remove(t, district)
