extends GameTest
## Security checkpoints (#344), the ways through a built one by vehicle on roads of 340 px, every
## road's driving width to come (#343): a car and a van (125 wide) drive each driving lane, in and
## out, at all eight places. On the roads as they are: `checkpoint_drive_through`.

const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A car and a van drive through checkpoints on 340 px roads",
		"description": "At all eight places with every road 340 across, a car and a van drive "
			+ "each lane through its one open arm.",
		"tags": ["worldgen", "district", "checkpoint", "arm", "drive", "van"],
		"timeout": 450.0,
	}


func configure(s: TestSetup) -> void:
	Ways.declare(s, true)
	s.set_static(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)


func run(t: TestContext) -> void:
	if not await Ways.board(t):
		return
	var across: Array[float] = [Ways.WIDE, Ways.WIDE, Ways.WIDE, Ways.WIDE]
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", across)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", across)
	StaticLedger.override(WorldGenCurbConfig, &"driving_width", Ways.WIDE)
	await _wide_roads(t)


## All eight places with every road's driving width `WIDE`: a car and a van.
func _wide_roads(t: TestContext) -> void:
	var district := await Ways.generate(t)
	var built := Ways.standing(district)
	t.require(built.size() == Checkpoints.PLACES, "%d wide checkpoints" % built.size())
	for checkpoint: Checkpoint in built:
		var at := "340 roads, place %d" % checkpoint.record["place"]
		t.expect_near(checkpoint.record["half"], Ways.WIDE * 0.5, 0.1, "%s: half the width" % at)
		for id: StringName in Ways.DRIVERS:
			await Ways.drive_through(t, checkpoint, id, at)
	await Ways.remove(t, district)
