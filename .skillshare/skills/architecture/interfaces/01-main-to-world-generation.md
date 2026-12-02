1. **Main (through `MatchBuilder`, interface 23) → World Generation**
   - `WorldGen.prewarm(with_furniture := false) -> void` — Main calls this at boot (after loading the settings), before opening setup: with a display it hands Objects' shared district
	 requests and the structure's flat 3D tiles (every catalogue floor, the street's two, the wall cap of each plan's thickness: `DistrictPrewarm`), to `PixelArt.warm`; headless it returns without warming. `with_furniture` (Main: the saved render mode is 3D, 3D picked on the settings page, a 3D match beginning; a 2D run never paints it) adds the furniture's flat 3D art (`DistrictPrewarm.furniture_requests`, interface 2).
   - `WorldGen.generate(seed, force_plan, front_entrance_world, parent) -> Node2D` — one lone house, unturned (its front door on the
	 south wall), from `HouseDefinitions.PLANS` only; one RNG for the whole run (the plan pick is its first draw), prints `House: <plan>
	 seed: N`; a doorway with no door (the roll, or `worldgen.doors` off) is an open archway, one with a door holds a `Door`
	 (`docs/doors.md` DR2 to DR4).
   - `WorldGen.generate_district(seed, force_plan, front_entrance_world, parent) -> Node2D` — a downtown district: a 3 x 3 grid of blocks, a **tower** in each, some with a **parking lot**,
	 streets, and a ring of 16 roofless **shells**. The centre tower is the **house**: `force_plan` (any house or tower plan, else a
	 tower plan by the seed), its front door on `front_entrance_world`. One seed reproduces the whole district. The root (a `Node2D`
	 `District` at the origin, so every position is world space) carries the metas `house`, `towers`, `rooms`, `streets`, `shells`,
	 `streetlights`, `clutter`, `walkways`, `lots`, `bays` and `lot_lamps`. `MatchBuilder.stage` generates one when the spec names no `house`.
   - District reads: `WorldGen.house_of(district) -> Node2D` (the house node, on which `get_rooms`, `get_openings`, `get_doors` and
	 `get_lobbies` read as for a lone house; null for no district), `district_rooms(district) -> Array` (every tower's rooms in world
	 space, the house's keys plain and a neighbour's `<block>:<key>`, block 0 to 8, so no two clash) and `district_bounds(district) ->
	 Rect2` (the street pieces' rect out to where the shells begin: what the nav bake must cover). Other reads: `DistrictReads`
	 (`get_towers(district)`: `{ block, plan, turn, node, rect, front, wall, shadow, podium, awning, sign }` per tower, block 4 the house;
	 `get_shells(district)`: `{ rect, node, holder }`; `get_district_street(district)`: `{ kind, role, rect, node, block }` per street
	 floor, `kind` `street` (asphalt), `sidewalk` or `lot`) and `WorldGen.get_streetlights` / `get_clutter` on the district root (the
	 lamps of every sidewalk, the sidewalk clutter).
   - Parking reads: `DistrictReads.get_bays` / `get_lots` / `get_lot_lamps` (the lit lots' posts), a record each, in world
	 space, empty for no district or with lots off; `get_bays` adds the roads' curb bays (`kind` `curb`). Records: `domain-worldgen` (`lots.md`, `curbs.md`).
   - `DistrictWalkways.of(district) -> Dictionary` — a district's walkway graph, for walking (a copy):
	 `{ nodes, neighbours, blocks }`, `nodes` a `PackedVector2Array` of world-space waypoints, `neighbours` an `Array` parallel to it
	 of `PackedInt32Array`s, the nodes a straight walk away (listed from both ends), `blocks` each node's block. Corner nodes mid-sidewalk round every block,
	 edges along the sidewalks and over each inner-road crossing (not the outer ring roads); none enters a tower, the
	 house included, or leaves the sidewalk outside a crossing. Clutter is not routed round. Empty for no district.
	 `DistrictWalkways.nearest(graph, point) -> int` — its node nearest `point` in a straight line, -1 for none.
   - `WorldGen.get_rooms(house) -> Array` — `{ key, type, rect }` dicts (world-space `rect`), from the house's `rooms` metadata.
   - `WorldGen.get_openings(house) -> Array` — `{ pos, width, front, exit, rooms, outward, door }` dicts, from its `openings` metadata:
	 `rooms` = keys of the rooms the doorway joins, `outward` parallel to `rooms` (each the unit normal out of that room through the
	 doorway's wall), `front` = the one front entrance (the south wall of a lone house; a tower faces whichever way it was turned), `exit` = a back/side/garage door (one room each), `door` = whether a door stands in it.
   - `WorldGen.get_doors(house) -> Array` — `{ node, opening, material, style }` dicts, from its `doors` metadata: `node` the `Door`
	 (interface 24, a child of the house's `Doors` node), `opening` that doorway's `get_openings` entry. Every front and exit doorway has
	 one, an interior doorway by its more private room's type (`DoorRules`), as its plan forces or forbids. Empty for a hand-laid layout
	 or with `worldgen.doors` off.
   - `WorldGen.get_lobbies(house) -> Array` — `{ room, rect, node, text }` per elevator lobby (a test read): `room` its key, `rect` its
	 world rect, `node` the floor stencil laid in it, `text` what it says ("WIP ELEVATOR LOBBY"). A tower has exactly one, empty of pieces
	 and clutter; a house plan has none.
   - `WorldGen.bounds(rooms) -> Rect2` — the bounding box of room dicts (zero `Rect2` for none).
   - Run-down dressing, read from the `wear`, `clutter`, `street` and `streetlights` metadata (empty for a hand-laid layout; of these four, the
	 match calls `get_street`, for a lone house's civilians): `WorldGen.get_wear(house)` — `{ room, pos, layer }` per wear cluster (`layer` the CanvasItem drawing that
	 room's wear, one per room); `WorldGen.get_clutter(house)` — `{ room, key, node }` per walk-over clutter piece (non-solid, never
	 carved into the nav map); `WorldGen.get_street(house)` — `{ kind, rect, node }` per piece of the street ring (`kind` `street` /
	 `sidewalk`; none registers a `SoundSurface`, interface 16, so footsteps out there stay `outdoor`); `WorldGen.get_streetlights(house)`
	 — `{ pos, node }` per lamp along the front sidewalk (`node`: a solid, anchored post carved into the nav map, its arm and head an
	 overhang; spacing `WorldGenStreetConfig.streetlight_every`; a lamp within `streetlight_door_clear` of a front or exit doorway, or
	 in the strip straight out of one, is dropped). The small items (`docs/stacked-items.md` SI9): `RoomItems.placed_in(house)` — `{ room,
	 key, node, on }` per item (`on` the piece it rests on, null for a floor stack's bottom), read from the `items` metadata; off with
	 `WorldGenItemConfig.enabled` (the test switch `worldgen.items`). `RoomItems.carry(base, definition, parent, room) -> Array` (SI13, SI14): sets the items a piece's `carries` rows name on it (`PieceCarries`; schema: `domain-objects` (`carries.md`)), `{ room, key, node, on, carried }` each; Testing calls it on a bare piece.
   - Read-only catalogue lookups (Testing places single pieces with them): `WorldGen.object_definition(key)` (for
	 `ObjectFactory.spawn`), `WorldGen.floor_definition(key)` (for `FloorFactory.spawn`), `WorldGen.door_definition(material, style)` (for `DoorFactory.spawn`),
	 `WorldGen.wall_style()` (the house wall `style` for `WallFactory.spawn`).
   - `WorldGen.annotate_layout(root, rooms, doors = [])` — for Testing's hand-built arenas: stores the same `rooms` / `openings`
	 metadata a generated house carries (a doorway declaring a `door` reports `door` true; a door on one room's wall only is the front entrance), so `get_rooms`, `get_openings` and
	 `NavBuilder` read them unchanged. No other caller writes those keys.

   `MatchBuilder` (23) generates a district (else stages the spec's house) with its front entrance where the spec puts it, fixes draw
   order and builds the nav map over every tower and street (9). Its `match_spawner.gd` places defenders and the invader team through the house's `get_rooms` / `get_openings`
   only (a neighbour tower is outside for the AI) (rules: `domain-main` (`placement.md`)), civilians on `get_district_street`'s sidewalks off `get_towers`' rects (walkways: `domain-ai` (`civilian.md`)), and hands every NPC the house's `get_openings` (tactical entry) and an invader the
   front entrance. No internals.
