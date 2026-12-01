extends RefCounted
## Test helper: the one place a test reaches a snapshot's private builder (`snapshot_demand.gd`),
## to read what it built, its targets or its context.

const SnapshotDemand = preload("res://scenes/ai/perception/snapshot/snapshot_demand.gd")


## The builder of `snap` (null: a hand-made snapshot).
static func builder_of(snap: Snapshot) -> SnapshotDemand:
	return snap._demand
