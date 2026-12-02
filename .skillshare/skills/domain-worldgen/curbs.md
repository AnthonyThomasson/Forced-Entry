# Curbside parking on a district's roads (`DistrictCurbs`, `WorldGenCurbConfig`)

Rules and tests: ticket #297 (its rules join `docs/parking.md` with the bays). Off (`WorldGenCurbConfig.enabled`, test switch `worldgen.curbs`) a district is built as without it; the
pinned worlds (seed-7 nav baseline, seed 98, the civilian indoors probes, `lighting/light_3d_dusk_and_sky`, the district-geometry tests) run with it off.

- **Choice.** Each of the eight roads draws one option from `rng_keyed([seed, "curb", axis, k])` (`axis` `across` or `down`), so no other draw shifts: `none`,
  `one` (a parking lane on one side), `both` or `cut_in` (a kerb extension on one side), by `WorldGenCurbConfig.weights`. An outer road (k 0 and 3) has a
  sidewalk on its block's side only: it never draws `both` and parks on that side. An inner road draws its side. `choose` gives `{ option, sides, lead }`,
  `sides` the unit vectors from the road toward each parked side, `lead` the parking px before the driving lanes.
- **Built width.** A road with parking is `driving_width` (300) plus `lane` (145) per parked side; one without keeps its config width. `DistrictLayout._axis`
  lays the built widths (`roads` reports them, `curbs` the choices, `leads` and `drives` where the driving lanes lie in each road) and so moves every block,
  tower, lot and shell past a road. `_plain_keys` lays the config widths with no parking: mark keys and glyph numbers do not move, and a floor that district
  has no key for (a junction cut into tiles by its width, a parked side) takes a key of its own from its `slot`, so a lot reseeds none of them.
- **Floors.** The road tile is the driving lanes alone: its centre dash, glyphs and `StreetMarks.lane_width` are the driving lanes', it is never cut across.
  Each parked side is a floor of its own beside it (`DistrictCurbs.runs`), `block` -1, `beside` the block it borders, along the same stretch of the road as
  the road tile. A **parking lane**: `kind` `street`, `role` `curb_lane`, a gutter on its sidewalk side (the road tile has none along it), the zebra over its
  width at each junction end (`marks.crossings`), no glyph. A **kerb extension** (`cut_in`): `kind` `sidewalk`, `role` `kerb`, a curb on the road side and at
  an end by asphalt, a `crossings` entry at each junction end (its zebra is painted over the extension, kerb to kerb, and makes its landing); the block's sidewalk drops its curb along a side the extension
  covers whole. Across a lot driveway's mouth a `cut_in` is `curb_lane` asphalt, with a curb at each end of the extension (`_gaps`).
- **Cut.** A parked side is cut at `WorldGenCurbConfig.lane_tile_max` (720), not `tile_max`: one lane wide, a block's side is one floor, not two (floors
  cost per frame in a match: the civilian match's p95 measured 19.4 to 19.7 ms against 20.7 with the 360 cut, and 18.6 with curbs off).
  With parking on, a junction is one floor up to `junction_tile_max` (720; the widest built is 590), not 2 x 2; with it off, `tile_max` as before.
- **Crossings.** Every crossing, the lane's too, has its landing (the strip grown by `sidewalk` each side), so over a parked road the union spans the lane.
  The walkway graph is unchanged and its crossing edges only grow longer.
- **Prewarm.** `DistrictPrewarm.street_requests` adds the driving width (crossing and lane glyph) and the lane's crossing (`SharedTextures.requests`'
  `crossing_widths`) when curbs are on.
