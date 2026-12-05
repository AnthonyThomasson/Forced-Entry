# Parking lots (`DistrictLots`, `WorldGenLotConfig`; interface 1)

`district_lots.gd` (`DistrictLots`) is the lots of a district as pure data (which blocks, each lot's design, the room it needs and
where it lies), tuned by `world_gen_lot_config.gd`. `DistrictLayout` lays them into its blocks and streets. The rules (P1 to P12; angled bays P23 to P27) and their tests:
`docs/parking.md`.

- **Which and what** (all draws their own, so a lot shifts no other): `[seed, "lots"]` picks 2 or 3 blocks; per lot block
  `[seed, "lot", block]` draws the position, side and bays, `[seed, "lot_angle", block]` the angle (`angle_weights` straight
  2, 45 1, 60 1) and `[seed, "lot_finish", block]` the structure (`open`, `lamps`, `fence`) and `worn`. Off (`enabled`, test
  switch `worldgen.lots`) a district is built as without them; test switch `worldgen.lot_angles` off makes every lot straight
  (`angles`), for a test whose seeded world must stay as it was (its reason is recorded where it is set).
- **Positions:** `a` beside the tower along its front street, one row of nose-in bays behind an aisle parallel to it; `b` beside the
  tower, the aisle running in from the front street with a row of bays on each side; `c` behind the tower, as `a` on the back
  street. `side` is the side of the tower (`a`, `b`) or the aisle end the driveway is at (`c`).
- **Room:** a lot lies in its block's tower area, against the sidewalk of the street it borders, at least half the tower's wall plus
  the podium band and `WorldGenTowerConfig.margin` off the tower's rooms; the block's column or row grows to fit.
- **Bays** (`bay_sizes`, across x nose to tail): `compact`, `standard`, `large`, at least one of each per lot, backs on the band
  round the lot, shallower ones stopping short of the aisle. A standard or large bay is wide enough on its own for its vehicle's
  front doors whatever its neighbour holds. World Generation names no vehicle.
- **Angled bays:** every bay of a lot lies at the lot's `angle` to its aisle (90, 60 or 45; the aisle per angle is
  `aisles`: 170, 195, 160). An angled bay is the straight bay of its variant turned (`bay_corners(variant, angle, lean)`,
  public, in a frame with the aisle along +x and the back on y = 0: the two back corners first, then the mouth ones): a
  parallelogram of perpendicular width W, sides D + W cot angle long, back and mouth along the aisle, so it takes W / sin
  angle along the row. Backs line up; the lot is as deep as its deepest bay (sides x sin angle) plus the aisle. The nose
  leans away from the driveway (`a`, `c`: along the aisle toward its far end; `b`: into the block, both rows, a
  herringbone), so the mouths sit toward the driveway. A lot's size covers every bay's corners and the line from each
  mouth along its axis to the aisle's far edge (at least a car's length: aisle / sin angle >= 220), in the lot's band.
  `bay_facing(angle, lean)` is the nose's unit vector.
- **Ground:** the block's sidewalk piece (its sidewalk strips apart: `curbs.md`) is split round the lot: sidewalk pieces (curbs on the pavement's outer sides only), the
  **driveway** (`kind` `sidewalk`, `role` `driveway`, no curb, so the walkway ring crosses it on sidewalk) and the lot (`kind` and
  `role` `lot`, asphalt, cut to `tile_max`, on the shared tile grid). A lot is not `sidewalk`, so no civilian starts in it.
- **Keep clear:** no street lamp or clutter stands in a lot, its driveway or that driveway's mouth (`DistrictKeepouts.lots`).
- **Marks:** a street floor's marks (and a road's lane glyphs) are seeded by its index in the district built without lots (the
  tile's `mark_key`; the floors that district has not take keys of their own), so a lot reseeds no other floor's marks.

## The records (interface 1)

World space, from the `bays` and `lots` metadata of the district root.

- `DistrictReads.get_bays(district)`: `{ rect, center, facing, angle, corners, variant, kind, block }` per bay: `angle` degrees
  from the aisle (90, 60 or 45), `corners` its four painted corners (a parallelogram, world space: the two on the back
  first, then the mouth one beside the second and the one beside the first), `rect` their bounding box, `center` the
  parallelogram's centre (where a car parks), `facing` the unit vector along the painted angle toward the nose, `variant`
  `compact` / `standard` / `large`, `kind` `lot`, `block` its lot's block. The curb bays of the roads (`curbs.md`) follow the
  lots' with the same fields (`angle` 90, `corners` its rect's, the two on the curb first) and a `road` index: `kind` `curb`,
  `block` the block whose sidewalk they border, `facing` along the curb. The loading zones (`loading.md`) follow those, alike but
  `variant` and `kind` `loading`, `block` the block each serves.
- `DistrictReads.get_lots(district)`: `{ block, position, side, angle, street, structure, worn, rect, aisle, driveway, mouth,
  lines, slants, fence, lamp_edge, lamps }` per lot: `position` `a` / `b` / `c`, `side` -1 or 1, `angle` its bays', `street` the
  unit vector to the street it borders, `structure` `open` / `lamps` / `fence`, `worn` bool; `rect`, `aisle`, `driveway` and
  `mouth` are `Rect2`s; `lines` the axis-aligned painted `Rect2`s (all of a straight lot's, the back lines of an angled
  lot's), `slants` the angled lot's slanted side lines as `PackedVector2Array([from, to])` centre lines `line_width` wide
  (none when straight), in the frame of `lines`.
- **Finish:** `fence` runs (`WorldGenLotConfig.fence_depth` deep; none unless the structure is `fence`) are stood by
  `LotFence.build` as `lot_fence` pieces (`StreetCatalog`: solid, anchored, 24 px high, carved on the nav map) under a `Lot
  Fences` node; `lamp_edge` (`Rect2()` unless `lamps`) is where `LotLamps.build` stands one or two `streetlight` posts, arms out
  over the lot, under `Lot Lamps`, drawn from `[seed, "lot_lamps", block]`. Their records are the lot's `lamps` and
  `DistrictReads.get_lot_lamps` (`lot_lamps`), never `streetlights`; their posts join the keepout posts before the clutter. The
  band and the runs lie off every bay, the aisle and the driveway, and a bay stays reachable from the driveway.
- **Paint:** each lot floor gets `marks.bays` `{ lines, slants, width, worn, seed, origin }` (`width` the paint's `line_width`, the slants' thickness) (`DistrictStreets._bays`): the lot's whole
  `lines`, `slants` and `worn`, the lot's own `seed` and the floor's corner in their frame. Objects lays the part of each
  line and slant on the floor (`laid("bay")`), breaks worn paint line by line from the lot's seed and stains the lot 1-3 times, each stain on the floor
  holding it (`laid("stain")`), so a lot is worn as one however `tile_max` cuts it (`objects/street_bay_marks`,
  `worldgen/district_lots_paint`).
