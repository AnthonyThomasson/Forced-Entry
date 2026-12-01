# Parking lots (`DistrictLots`, `WorldGenLotConfig`; interface 1)

`district_lots.gd` (`DistrictLots`) is the lots of a district as pure data (which blocks, each lot's design, the room it needs and
where it lies), tuned by `world_gen_lot_config.gd`. `DistrictLayout` lays them into its blocks and streets.

- **Which and what** (all draws their own, so a lot shifts no other): `[seed, "lots"]` picks 2 or 3 blocks; per lot block
  `[seed, "lot", block]` draws the position, side and bays, and `[seed, "lot_finish", block]` the structure (`open`, `lamps`,
  `fence`) and `worn`. Off (`enabled`, test switch `worldgen.lots`) a district is built as without them.
- **Positions:** `a` beside the tower along its front street, one row of nose-in bays behind an aisle parallel to it; `b` beside the
  tower, the aisle running in from the front street with a row of bays on each side; `c` behind the tower, as `a` on the back
  street. `side` is the side of the tower (`a`, `b`) or the aisle end the driveway is at (`c`).
- **Room:** a lot lies in its block's tower area, against the sidewalk of the street it borders, at least half the tower's wall plus
  the podium band and `WorldGenTowerConfig.margin` off the tower's rooms; the block's column or row grows to fit.
- **Bays** (`bay_sizes`, across x nose to tail): `compact`, `standard`, `large`, at least one of each per lot, backs on the band
  round the lot, shallower ones stopping short of the aisle. A standard or large bay is wide enough on its own for its vehicle's
  front doors whatever its neighbour holds. World Generation names no vehicle.
- **Ground:** the block's sidewalk piece is split round the lot: sidewalk pieces (curbs on the pavement's outer sides only), the
  **driveway** (`kind` `sidewalk`, `role` `driveway`, no curb, so the walkway ring crosses it on sidewalk) and the lot (`kind` and
  `role` `lot`, asphalt, cut to `tile_max`, on the shared tile grid). A lot is not `sidewalk`, so no civilian starts in it.
- **Keep clear:** no street lamp or clutter stands in a lot, its driveway or that driveway's mouth (`DistrictKeepouts.lots`).
- **Data not yet spawned:** a lot record carries its bay `lines`, its `fence` runs, its `lamp_edge` and `lamps` (empty): nothing
  paints, fences or lights a lot yet.
