# Parking lots

Surface parking beside the towers of a district (#295): a lot is asphalt inside a block with painted **bays** of three
variants, an **aisle** and a **driveway** across the sidewalk to the street, and a **finish** (open, lamps or a low fence,
fresh or worn paint). Parked cars come later (ambient cars); angled bays (#296), curbside parking (#297), loading zones
(#298) and per-road widths (#294) are other tickets. Rules P1 to P12, each enforced by the tests named under it
(`tools/run_tests.sh <id>`), following the convention of `docs/doors.md`. The code: `DistrictLots` and `DistrictLayout`
(`.claude/skills/domain-worldgen/lots.md`); tuning `WorldGenLotConfig`. Terms: `GLOSSARY.md` (parking lot, bay, bay variant,
aisle, driveway, lot finish).

## Which blocks, where, how much room

**P1. Which blocks.** Per district the seed picks 2 or 3 of the nine blocks (the house's may be one), from RNG streams of
their own (`[seed, "lots"]`, per block `[seed, "lot", block]` and `[seed, "lot_finish", block]`), so no other draw shifts. A seed
reproduces its lots exactly. `WorldGenLotConfig.enabled` (test switch `worldgen.lots`) turns lots off: a district is then built
exactly as before. The worlds pinned to a layout run with lots off.
Tests: `worldgen/district_lots` (2 or 3 lots over a sweep of seeds, one per block, the same twice),
`navigation/bake_matches_recorded_colliders`, `navigation/steering_seams_welded_seed_5`,
`ai/civilian/civilian_hides_in_a_tower`, `ai/civilian/civilian_flees_away_from_a_shot`,
`ai/civilian/civilian_match_start_seed_98`, `ai/civilian/civilian_never_runs_past_the_shooter`,
`ai/civilian/civilian_leaves_a_sealed_pocket`, `ai/civilian/civilian_turns_from_a_shot_ahead`,
`lighting/light_3d_dusk_and_sky` (the last nine run with lots off: their pinned worlds are as before).

**P2. Where.** Per lot the seed picks one position: **a** beside the tower, on either side, aisle parallel to the front street with
one row of nose-in bays behind it; **b** beside the tower, aisle running from the front street into the block with a row of
bays on each side; **c** behind the tower, driveway onto the street behind. The lot stays off the tower's body (its rooms grown by
half the wall, the podium band and `WorldGenTowerConfig.margin`); the podium is unchanged.
Tests: `worldgen/district_lots` (each position over the sweep; beside, behind and on its street's sidewalk; every bay noses away from its aisle),
`worldgen/district_lots_clear` (off the tower and podium).

**P3. Room.** A block that lacks the room for its lot grows its column (width) or row (depth). A block without a lot keeps its
plan, turn, tower build, lamp and clutter draws, and its tower stays against its front edge (its place may shift with the
grown grid).
Tests: `worldgen/district_lots` (the blocks without a lot as in the district built with lots off), `worldgen/district_lots_clear` (a lot lies in its block).

## The bays

**P4. Three bay variants.** **Compact** (a car only, tight), **standard** (a car that opens both front doors whatever is parked in the
neighbouring bays) and **large** (a van that opens its front-left door likewise), sizes in `WorldGenLotConfig.bay_sizes` (World
Generation; it names no vehicle); depths fit a car (220) or van (260) lengthwise. A neighbour may stand against the line the two
bays share, over its paint to the far edge (half `line_width` past the line's centre), so the widths are at least a car's 110
+ 2 x 54.06 (its door's reach) + `line_width` 4 = **222.1** (standard; 226) and a van's 125 + 2 x 51.26 + 4 = **231.5** (large; 236).
Every lot has at least one bay of each variant, the rest drawn by weights. Bays are painted as white lines on the lot's asphalt,
worn paint faded and broken.
Tests: `worldgen/district_lots` (a bay of each variant per lot, each at least as big as what it holds, the standard and large
ones at least the widths above, compact tight), `objects/street_bay_marks` (the lines laid, worn ones faded),
`worldgen/district_lots_paint` (the lots' lines painted on their floors).

**P5. A bay takes its vehicle.** A real car parked nose-in in the middle of a compact and of a standard bay, and a real van in a
large bay, lies wholly inside the bay's lines (the lines centred on its sides and back) and within its depth.
Tests: `vehicle/bay_fit` (bays laid from `WorldGenLotConfig` in an arena).

**P6. Doors open beside neighbours.** With cars in both neighbouring bays, compact ones (the narrowest) standing against the lines they
share with the bay, a car in a standard bay boards by both front doors and a van in a large bay by its front-left door (V1,
`docs/vehicles.md`), each time opening only that door. The width is self-contained: no rule between neighbours' variants.
Controls: a neighbour 4 px nearer blocks the car's front-left, the car's front-right and the van's front-left door.
Tests: `vehicle/bay_doors_open`.

## The ways and the finish

**P7. Aisle and driveway.** Each at least a van's width (125) and a margin, at least 150 px (`aisle` 170, `driveway` 160). The
driveway is a curb cut: sidewalk paving across the whole sidewalk from the aisle to the street, with no curb on its road side,
so walkers on it stay on the sidewalk.
Tests: `worldgen/district_lots_clear` (widths, the driveway the sidewalk's depth, aisle to street), `worldgen/district_lots_ground`
(no curb on the road side).

**P8. Finish.** Per lot the seed draws a structure: **open** (asphalt and lines), **lamps** (one or two lamp posts on the lot's back
edge, off bays, aisle and driveway) or **low fence** (a solid anchored `lot_fence` piece along the sides away from the street
and the tower; the street side stays open); and independently **worn** or fresh paint (worn: faded, broken lines and oil-stain
decals, nothing solid).
Tests: `worldgen/district_lots` (every structure and worn or fresh over the sweep; the fence and lamp data off the bays and aisle),
`objects/street_bay_marks` (worn lots fade the bay lines), `worldgen/district_lots_finish` (a fenced lot's `lot_fence` runs and a
lit lot's one or two lamp posts stand, apart from the street lamps, off every bay, aisle, driveway and mouth), `objects/lot_fence`
(solid, anchored, a twin 17 to 30 px high, carved on the nav map, stops a walker), `worldgen/lot_fence_runs` (runs stood end to end,
pre-warmed art), `worldgen/district_lots_reach` and `district_lots_reach_a` (fence and lamps carved, every bay reachable).

**P9. Keep clear.** Nothing solid (street lamp, clutter, podium, fence, lot lamp) stands in a lot's bays, aisle or driveway; no
lamp or clutter in a driveway's mouth (the driveway's width plus `mouth_margin`, across the whole sidewalk).
Tests: `worldgen/district_lots_clear`.

## The ground, the reads, the walkers

**P10. Ground.** A lot is asphalt floor (the street light layer, no sound surface, the district's tile grid) cut to at most
`tile_max` on a side, inside `district_bounds`, walkable on the baked nav map (a path from the driveway to each bay's centre;
only a fence and lot lamps carved) and lit by the street layer. A lot is not `sidewalk`, so no civilian starts in it, but
civilians may walk through it.
Tests: `worldgen/district_lots_ground`.

**P11. Reads.** `DistrictReads.get_bays(district)`: per bay `{ rect, center, facing, variant, kind "lot", block }`;
`DistrictReads.get_lots(district)`: per lot `{ rect, aisle, driveway, mouth, block, position, structure, worn, fence, lamps, ... }`
(`lots.md`), in world space; lot lamps are apart from the street lamps.
Tests: `worldgen/district_lots` (the records against the pieces), `worldgen/district_lots_ground`.

**P12. Walkways and civilians.** The walkway graph and the civilians work with lots: a walkway that crosses a driveway stays on
the sidewalk, and the district stays within the perf budget.
Tests: `worldgen/district_walkways` (a walk over a driveway on sidewalk), the civilian tests (`ai/civilian/`), the district perf tests (`tools/run_tests.sh --domain=perf`).
