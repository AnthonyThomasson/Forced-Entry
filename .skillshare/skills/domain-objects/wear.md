# Wear and the street's marks (`decals/`, interfaces 2, 30)

Damage is decals placed in the world, never in a tile (a tile carries only even grain and seam dirt, so no mark repeats on its
grid). `decal_layer.gd` is a plain holder of `[texture, rect, kind]` marks; the 3D render lays them as flat decals (`wear-meshes.md`), their textures the painters' flat art (`ObjectArt.flat_facing`).

- **A room's wear** (`BuildingWalls.add_wear`; `room_wear.gd`): World-Gen places the clusters (seeded); the room's
  wear node decides each cluster's 1-3 floor marks by the floor's pattern (planks break along a row, tiles go missing on the grid,
  carpet wears bald, concrete cracks and takes oil; grid marks snap to the painter's own numbers, `FloorPainter.row_px` /
  `cell_px` / `parquet_strip`), and with `ObjectArtWearConfig.wall_chance` a mark on the free wall beside it. Two layers,
  `FloorWear` and `WallWear`, built after every room's floor and walls so they draw over them.
- **The street's marks** (`street_marks.gd`, from the definition's `marks` `{ seed, lane, edges, crossings, glyphs, along_x, bays, zones }`): sidewalk slabs,
  cracks, stains, gum, weeds and the curb along `edges`; on a road the lane dashes, cracks, patches, oil, and gutter litter and puddles,
  and at a junction's end a worn zebra and stop line (`crossings`, a kerb strip too) and a lane number and arrow (`glyphs`); a
  lot's bay lines (`bays`) and a parked side's loading zones (`zones`): `wear-meshes.md`; `laid(kind)` says where they went.
- **`DecalFactory`** (`decals/decal_factory.gd`, interface 2) lays the floor `stencil` (floor text in a hazard border, painted upright on a canvas
  the size of the area so a turned building does not turn it): a plain `StencilDecal` node at the area's corner holding the flat texture,
  with no collider; the 3D render lays it (`StencilMesh`).

Tests: `tests/objects/`.
