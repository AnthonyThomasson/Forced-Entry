extends GameTest
## Security checkpoints (#344), the published points against the real parts: a civilian standing at
## `gate_in` or `gate_out` never holds the gate open, and the longest vehicle waiting at `wait_in`
## or `wait_out` never holds an arm up, even when either stops a few px past its point, toward the
## gate or the arm.
## The records are a district's (`DistrictReads.get_checkpoints`), the arms and gate built from them
## (`CheckpointFactory`), at all eight places and with the booth on either side of the road.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const DISTRICT_SEED := 1
## How far (px) past its point a walker, and a vehicle, may stop.
const WALKER_SLOP := 3.0
const CAR_SLOP := 8.0
## Longer than an arm or the gate takes to open or to shut, s.
const SWING := 1.3
## Where the van and the walker stand before they are put at a checkpoint.
const PARKED := Vector2(-600, -600)


func describe() -> Dictionary:
	return {
		"name": "Waiting at a checkpoint never holds its gate or arms open",
		"description": "At every checkpoint of a district, either booth side, a civilian at either "
			+ "gate point lets the gate shut and a van at either wait point lets both arms down.",
		"tags": ["worldgen", "district", "checkpoint", "gate", "arm"],
		"timeout": 240.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.set_static(WorldGenCheckpointConfig, &"count", Checkpoints.PLACES)
	s.switch(&"nav.rebake", false)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", PARKED + Vector2(0, -300), civilian)
	s.actor(&"driver", &"puppet", PARKED + Vector2(300, 0), civilian)
	s.vehicle(&"van", &"van", PARKED)


func run(t: TestContext) -> void:
	var van := t.vehicle(&"van") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", van, &"front_left"), "the civilian gets in"
	):
		return
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := WorldGen.generate_district(DISTRICT_SEED, "", District.ENTRANCE, t.world)
		# it stands while its checkpoints are checked: the van needs its floors
		var records := DistrictReads.get_checkpoints(district)
		await t.frames(3)
		t.require(records.size() == Checkpoints.PLACES, "side %d: %d records" % [
			side, records.size(),
		])
		for record: Dictionary in records:
			await _check_record(t, record, "side %d, place %d %s" % [
				side, record["place"], record["outward"],
			])
		district.queue_free()
		await t.frames(2)


## The gate and both arms of `record`, shut over someone at its gate and wait points.
func _check_record(t: TestContext, record: Dictionary, at: String) -> void:
	var checkpoint := CheckpointFactory.spawn(record, t.world.house)
	await t.frames(3)
	var people: Dictionary = record["points"]["people"]
	var cars: Dictionary = record["points"]["cars"]
	var outward: Vector2 = record["outward"]
	await _check_shut(t, checkpoint, {
		"at": "%s: gate_in, wait_in" % at,
		"walker": people["gate_in"] - outward * WALKER_SLOP,
		# coming in they head for the city, so past their points is inward
		"van": cars["wait_in"] - outward * CAR_SLOP,
		"heading": (-outward).angle(),
	})
	await _check_shut(t, checkpoint, {
		"at": "%s: gate_out, wait_out" % at,
		"walker": people["gate_out"] + outward * WALKER_SLOP,
		"van": cars["wait_out"] + outward * CAR_SLOP,
		"heading": outward.angle(),
	})
	checkpoint.queue_free()
	await t.frames(2)


## Open `checkpoint`'s gate and arms, stand the walker and the van where `spot` says, and ask all
## three to shut.
func _check_shut(t: TestContext, checkpoint: Checkpoint, spot: Dictionary) -> void:
	var walker := t.actor(&"walker") as Node2D
	var van := t.vehicle(&"van") as Node2D
	walker.global_position = PARKED + Vector2(0, -300)
	await VehicleRide.move_vehicle(t, van, PARKED, 0.0)
	var arms: Array = [checkpoint.arm_in, checkpoint.arm_out]
	var opened: bool = checkpoint.gate.request_open(walker)
	for arm: CheckpointPart in arms:
		opened = arm.request_open(van) and opened
	await t.seconds(SWING)
	if not t.check(opened and checkpoint.gate.is_open(), "%s: they open" % spot["at"]):
		return
	walker.global_position = spot["walker"]
	await VehicleRide.move_vehicle(t, van, spot["van"], spot["heading"])
	checkpoint.gate.request_close()
	for arm: CheckpointPart in arms:
		arm.request_close()
	await t.seconds(SWING)
	var height := (TwinSpace.twin_for(van) as Node3D).global_position.y / RenderConfig.unit
	# the road lies a kerb (3 px) below the pavement; a van with no floor under it is soon far below
	t.require(height > -8.0, "%s: the van fell to %.1f px" % [spot["at"], height])
	t.check(checkpoint.gate.open_amount() == 0.0,
		"%s: the gate stays %.2f open" % [spot["at"], checkpoint.gate.open_amount()])
	for arm: CheckpointPart in arms:
		t.check(arm.open_amount() == 0.0,
			"%s: %s stays %.2f up" % [spot["at"], arm.name, arm.open_amount()])
