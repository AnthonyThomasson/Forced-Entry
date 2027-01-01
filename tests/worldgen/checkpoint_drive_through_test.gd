extends GameTest
## Security checkpoints (#344), the ways through a built one by vehicle, hardware and all: a
## civilian's vehicle drives each driving lane, in and out, with only that lane's arm up, without
## being turned or stopped, and past 200 px of road touching no post. First on the district's roads
## with the booth on either side, then on narrow ones, where a car fits every lane, a 200 px road's
## 100 px one too, and a van (125 wide) a 300 px road's. Car and van at all eight places of the
## district's roads: `checkpoint_drive_wide_roads`; on foot: `checkpoint_walk_through`.
## Re-pinned for #343: every district road drives 340 px, not 200 plain and 300 parked, so the
## narrow roads the second part is about are set here (`NARROW`, `NARROW_PARKED`).

const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
## The driving widths (px) the narrow part is about: a road with no parked side, and one with.
const NARROW := 200.0
const NARROW_PARKED := 300.0


func describe() -> Dictionary:
	return {
		"name": "A civilian drives through a built checkpoint",
		"description": "Along each driving lane through its one open arm by car and, on roads "
			+ "wide enough, by van, with all the hardware standing: the booth on either side, then "
			+ "all eight places on 200 and 300 px roads.",
		"tags": ["worldgen", "district", "checkpoint", "arm", "drive", "van"],
		"timeout": 450.0,
	}


func configure(s: TestSetup) -> void:
	Ways.declare(s, true)


func run(t: TestContext) -> void:
	if not await Ways.board(t):
		return
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := await Ways.generate(t)
		var built := Ways.standing(district)
		t.require(built.size() == 3, "side %d: %d checkpoints" % [side, built.size()])
		for checkpoint: Checkpoint in built:
			var at := "side %d, place %d" % [side, checkpoint.record["place"]]
			await Ways.drive_through(t, checkpoint, &"car", at)
		await Ways.remove(t, district)
	StaticLedger.override(WorldGenCheckpointConfig, &"side", 1)
	StaticLedger.override(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	await _narrow_roads(t)


## All eight places on narrow roads: a car through plain (200) and parked (300) roads, a van
## through the parked ones.
func _narrow_roads(t: TestContext) -> void:
	var across: Array[float] = [NARROW, NARROW, NARROW, NARROW]
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_across", across)
	StaticLedger.override(WorldGenDistrictConfig, &"road_widths_down", across)
	StaticLedger.override(WorldGenCurbConfig, &"driving_width", NARROW_PARKED)
	var district := await Ways.generate(t)
	var halves := {}
	for checkpoint: Checkpoint in Ways.standing(district):
		var half: float = checkpoint.record["half"]
		var at := "narrow roads, place %d (half %d)" % [checkpoint.record["place"], half]
		halves[half] = true
		await Ways.drive_through(t, checkpoint, &"car", at)
		if half > 100.0:
			await Ways.drive_through(t, checkpoint, &"van", at)
	t.check(halves.has(100.0) and halves.has(150.0), "plain and parked roads: %s" % [halves.keys()])
	await Ways.remove(t, district)
