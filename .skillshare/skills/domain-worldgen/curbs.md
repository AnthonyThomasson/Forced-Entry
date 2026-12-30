# Curbside parking on a district's roads (`DistrictCurbs`, `WorldGenCurbConfig`)

Rules and tests: `docs/parking.md` P13 to P22. Loading zones: `loading.md`. Off (`WorldGenCurbConfig.enabled`, test switch `worldgen.curbs`) a district is built as without it; the
pinned worlds (seed-7 nav baseline, seed 98, the civilian indoors probes, `lighting/light_3d_dusk_and_sky`, the district-geometry tests) run with it off.

- **Choice.** Each of the eight roads draws one option from `rng_keyed([seed, "curb", axis, k])` (`axis` `across` or `down`), so no other draw shifts: `none`,
  `one` (a parking lane on one side), `both` or `cut_in` (a kerb extension on one side), by `WorldGenCurbConfig.weights`. An outer road (k 0 and 3) has a
  sidewalk on its block's side only: it never draws `both` and parks on that side. An inner road draws its side. `choose` gives `{ option, sides, lead }`,
  `sides` the unit vectors from the road toward each parked side, `lead` the parking px before the driving lanes. A side parked for a
  loading zone besides is added by `with_side(pick, toward, before)`, which lists it in `forced`; `is_cut(pick, toward)` says
  whether a side is a kerb extension (its road drew `cut_in`, or it is forced). Ask it, never `option` alone: a road may have a
  lane on one side and an extension on the other.
- **Built width.** A road with parking is `driving_width` (340) plus `lane` (145) per parked side; one without keeps its config width (340 by default: two 170 px lanes, as a parked road's). `DistrictLayout._axis`
  lays the built widths (`roads` reports them, `curbs` the choices, `leads` and `drives` where the driving lanes lie in each road) and so moves every block,
  tower, lot and shell past a road. `_plain_keys` lays the config widths with no parking: mark keys and glyph numbers do not move, and a floor that district
  has no key for (a junction cut into tiles by its width, a parked side) takes a key of its own from its `slot`, so a lot reseeds none of them.
- **Floors.** The road tile is the driving lanes alone: its centre dash, glyphs and `StreetMarks.lane_width` are the driving lanes', it is never cut across.
  Each parked side is a floor of its own beside it (`DistrictCurbs.runs`), `block` -1, `beside` the block it borders, along the same stretch of the road as
  the road tile. A **parking lane**: `kind` `street`, `role` `curb_lane`, a gutter on its sidewalk side (the road tile has none along it), the zebra over its
  width at each junction end (`marks.crossings`), no glyph. A **kerb extension** (`cut_in`): `kind` `sidewalk`, `role` `kerb`, a curb on the road side and at
  an end by asphalt, a `crossings` entry at each junction end (its zebra is painted over the extension, kerb to kerb, and makes its landing); the block's sidewalk drops its curb along a side the extension
  covers whole. Across a lot driveway's mouth an extension is `curb_lane` asphalt, with a curb at each end of it (`mouths`).
- **Cut.** A parked side is cut at `WorldGenCurbConfig.lane_tile_max` (720), not `tile_max`: one lane wide, a block's side is one floor, not two (floors
  cost per frame in a match: the civilian match's p95 measured 19.4 to 19.7 ms against 20.7 with the 360 cut, and 18.6 with curbs off).
  With parking on, a junction is one floor up to `WorldGenDistrictConfig.junction_tile_max` (720; the widest built is 630), not 2 x 2; with it off, `tile_max` as before.
- **Crossings.** Every crossing, the lane's too, has its landing (the strip grown by `sidewalk` each side), so over a parked road the union spans the lane.
  The walkway graph is unchanged and its crossing edges only grow longer.
- **Curb bays** (`DistrictCurbs.plan(seed, grid, blocks, zones) -> { runs, bays, bands, sides }`, `grid` `{ across, down, lots }`, pure data in the layout's frame, beside
  the floors it adds). Each road side draws from `[seed, "curb_bays", axis, k, toward]`. Its three segments' free stretches
  (`_free`) are the segment less the junction approach (`crossing_reach` 58 + `approach` 60 at each end) and `_blocked`, each grown by
  `margin`: the lot driveway mouths (`mouths`), the side's loading zones, the strips of every tower's door zones across the lane (`HouseSpawner.door_zones`, the
  strips the street lamps keep off, found without building the tower) and where a tower's body (rooms grown by the podium band and
  margin) would be in a bay's door band (`door_band` 55 past the lane's outer edge: a podium nearer than the door's reach stops the
  door). `fill(free, required, rng, ahead)` lays groups of `group_sizes` bays with `gaps` between and the whole slid along the stretch:
  `required` (the variants the side lacks, shuffled) first where they fit, else by `variant_weights` among those that fit. It keeps
  the room for what `required` still holds in this stretch and the `ahead` ones (`_placeable`: a group runs on past its drawn size,
  a gap shrinks to its least, when it must), so a side whose stretches can hold one bay of each variant has all three
  (`docs/parking.md` P16; `bay_sides` in the layout: `{ road, toward, free, variants }`).
  A bay is `bay_lengths[variant]` along the curb by the whole `lane`; its `facing` is `TRAFFIC[toward]`, the lane's right-hand
  direction (the lane the glyphs lie in). Records `{ rect, center, facing, angle 90, corners, variant, kind "curb", block, road }`
  (`angle` and `corners` as a lot's bay: its lines are square to the curb; the corners the rect's, the two on the curb first) (`road` 0 to 3 the
  roads along y, 4 to 7 along x); `bands` one door band `Rect2` per bay. `DistrictLayout.compute` reports them as
  `bays` and `bay_bands` beside `roads` (built widths) and `curbs` (the choices): interface 1.
- **Notches.** On a cut-in road each group is an asphalt run (`curb_lane`, `notch`, `faces` the block's side it lies against) in the
  kerb extension, which stands between notches (curbs on both ends already). The block's sidewalk behind a notch gets its curb:
  `DistrictLayout._kerbed` cuts its pieces at the notch's ends (`_sliced`) so a slice lies wholly behind the notch (curb kept) or
  wholly behind the extension (curb dropped).
- **Paint.** A floor holding bays carries `lines` (layout frame `Rect2`s: `line_width` across the lane at each bay's end, not at a
  notch's outer ends, and one along the road side); `DistrictStreets` hands them as `marks.bays` (`{ lines, worn false, seed, origin }`,
  the lots' shape: `StreetMarks` and the street mesh paint them unchanged).
- **Keepouts.** `DistrictSpawner` puts each bay and each loading zone, with its door band, in `DistrictKeepouts.bays`: the lamps (`taken.landings + lots +
  bays`) and the clutter (`clear`) keep out, so they fall in the gaps. The records are shifted by the spawn `delta` and follow the
  lots' in the `bays` meta, the zones after them (`DistrictReads.get_bays`).
- **Prewarm.** `DistrictPrewarm.street_requests` adds the driving width (crossing and lane glyph) and the lane's crossing (`ObjectPrewarm.street`'s
  `crossing_widths`) when curbs are on, and the zones' word (`words`) when loading zones are too.
