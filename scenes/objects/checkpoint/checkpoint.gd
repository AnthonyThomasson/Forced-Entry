class_name Checkpoint
extends Node2D
## Objects domain, the moving parts of one security checkpoint, built from its record
## by `CheckpointFactory`: the two barrier arms (`arm_in` over the inbound lane, `arm_out` over the
## outbound one) and the pedestrian gate.

## The record it was built from.
var record: Dictionary = {}
var arm_in: CheckpointArm
var arm_out: CheckpointArm
var gate: CheckpointGate
