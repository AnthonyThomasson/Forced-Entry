extends GameTest
## Security checkpoints (#344): the crossing in front of the arms leads walkers to the gate. With
## all the hardware standing, a civilian walks from the other sidewalk over it to the gate's side
## and up to `gate_out`, the booth on either side of the road.

const District := preload("res://tests/_worldgen/district_probe.gd")
const SEED := 1
const PARKED := Vector2(-600, -600)
## The middle of the crossing in front of the arms, own y (its far edge 260, its reach 58).
const CROSSING_Y := -231.0
## How far (px) out past the driving lanes, on the other sidewalk, the walker sets out from.
const ACROSS := 40.0


func describe() -> Dictionary:
	return {
		"name": "The crossing before a checkpoint's arms leads to its gate",
		"description": "At three checkpoints for each booth side a civilian walks from the other "
			+ "sidewalk over the front crossing and up to the gate.",
		"tags": ["worldgen", "district", "checkpoint", "gate", "crossing"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.actor(&"walker", &"puppet", PARKED, { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	for side: int in [1, -1]:
		StaticLedger.override(WorldGenCheckpointConfig, &"side", side)
		var district := WorldGen.generate_district(SEED, "", District.ENTRANCE, t.world)
		await t.frames(3)
		var built := district.find_children("*", "Node2D", true, false).filter(
			func(node: Node) -> bool: return node is Checkpoint,
		)
		t.require(built.size() == 3, "side %d: %d checkpoints" % [side, built.size()])
		for checkpoint: Checkpoint in built:
			await _walk(t, checkpoint, "side %d, place %d" % [side, checkpoint.record["place"]])
		district.queue_free()
		await t.frames(2)


## Over the crossing to the gate's side, then up to the gate.
func _walk(t: TestContext, checkpoint: Checkpoint, at: String) -> void:
	var walker := t.actor(&"walker") as Node2D
	var puppet := t.puppet(&"walker")
	var record := checkpoint.record
	var frame: Transform2D = record["frame"]
	var back := frame.affine_inverse()
	var side: float = record["side"]
	var gate_out: Vector2 = record["points"]["people"]["gate_out"]
	walker.global_position = frame * Vector2(-side * (record["half"] + ACROSS), CROSSING_Y)
	await t.frames(3)
	for leg: Vector2 in [frame * Vector2((back * gate_out).x, CROSSING_Y), gate_out]:
		puppet.walk_to(leg)
		var there := await t.until(
			func(): return walker.global_position.distance_to(leg) < 8.0, 6.0,
		)
		t.check(there, "%s: the walker reaches %v (at %v)"
				% [at, back * leg, back * walker.global_position])
	puppet.stop()
	walker.global_position = PARKED
