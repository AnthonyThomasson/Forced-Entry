class_name Checkpoint
extends Node2D
## Objects domain, one security checkpoint, built from its record by `CheckpointFactory`: its moving
## parts, the two barrier arms (`arm_in` over the inbound lane, `arm_out` over the outbound one) and
## the pedestrian gate, the unseen line across the opening, and as children the still hardware round
## them (`CheckpointSolid`, `CheckpointHardware`).

## The record it was built from.
var record: Dictionary = {}
var arm_in: CheckpointArm
var arm_out: CheckpointArm
var gate: CheckpointGate
var line: CheckpointLine
