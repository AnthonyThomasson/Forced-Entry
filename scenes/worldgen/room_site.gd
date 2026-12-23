class_name RoomSite extends RefCounted
## One room as the house being built knows it, which RoomFurnisher and RoomDresser read: its plan
## entry, its walls' thickness, the doorway boxes nothing may stand in, the solid furniture placed
## in it, the node its furniture and clutter go under, the building its walls, floor and wear are
## part of and the run's seed. HouseSpawner fills it per room; RoomFurnisher appends to `solids`.
## Rects are in the house's space.

## The plan's room, `{ key, type, rect }`.
var room: Dictionary = {}
## The house's walls, floors and wear (Objects' `BuildingWalls`), which every room of it shares.
var building: BuildingWalls = null
## The thickness of its walls, px.
var wall_thickness: float = 0.0
## The doorway clearance boxes furniture and dressing stay out of.
var blocked: Array = []
## The footprint (Rect2) of every solid piece of furniture placed so far.
var solids: Array = []
## The node its furniture and clutter are spawned under.
var furniture: Node = null
## Every piece of furniture placed in it, `{ key, definition, node }`, in the order placed: what
## `RoomItems` reads for the flat tops.
var pieces: Array = []
## The node its items (small pieces on tops, floor stacks) are spawned under.
var items: Node = null
## The run's seed, which the room's own dressing RNGs are seeded from.
var run_seed: int = 0
