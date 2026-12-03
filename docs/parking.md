# Parking lots

Surface parking beside the towers of a district (#295): a lot is asphalt inside a block with painted **bays** of three
variants, straight or angled (#296), an **aisle** and a **driveway** across the sidewalk to the street, and a **finish** (open,
lamps or a low fence, fresh or worn paint). Parked cars come later (ambient cars); curbside parking (#297), loading zones
(#298) and per-road widths (#294) are other tickets. Rules P1 to P17, each enforced by the tests named under it
(`tools/run_tests.sh <id>`), following the convention of `docs/doors.md`. The code: `DistrictLots` and `DistrictLayout`
(`.claude/skills/domain-worldgen/lots.md`); tuning `WorldGenLotConfig`. Terms: `GLOSSARY.md` (parking lot, bay, bay variant,
aisle, driveway, lot finish).

## Which blocks, where, how much room

**P1. Which blocks.** Per district the seed picks 2 or 3 of the nine blocks (the house's may be one), from RNG streams of
their own (`[seed, "lots"]`, per block `[seed, "lot", block]`, `[seed, "lot_angle", block]` and `[seed, "lot_finish", block]`),
so no other draw shifts. A seed reproduces its lots exactly. `WorldGenLotConfig.enabled` (test switch `worldgen.lots`) turns lots
off: a district is then built exactly as before. The worlds pinned to a layout run with lots off; a few pinned to straight lots
only run with `worldgen.lot_angles` off (P13).
Tests: `worldgen/district_lots` (2 or 3 lots over a sweep of seeds, one per block, the same twice),
`navigation/bake_matches_recorded_colliders`,
`ai/civilian/civilian_hides_in_a_tower`, `ai/civilian/civilian_flees_away_from_a_shot`,
`ai/civilian/civilian_match_start_seed_98`, `ai/civilian/civilian_never_runs_past_the_shooter`,
`ai/civilian/civilian_leaves_a_sealed_pocket`, `ai/civilian/civilian_turns_from_a_shot_ahead`,
`lighting/light_3d_dusk_and_sky` (the last eight run with lots off: their pinned worlds are as before).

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
Tests: `vehicle/bay_fit` (bays laid from `WorldGenLotConfig` in an arena; also the angled rows at 45 and 60 degrees, P14).

**P6. Doors open beside neighbours.** With cars in both neighbouring bays, compact ones (the narrowest) standing against the lines they
share with the bay, a car in a standard bay boards by both front doors and a van in a large bay by its front-left door (V1,
`docs/vehicles.md`), each time opening only that door. The width is self-contained: no rule between neighbours' variants.
Controls: a neighbour 4 px nearer blocks the car's front-left, the car's front-right and the van's front-left door.
At 45 and 60 degrees (P14) the neighbours' bays are staggered along the cars' axis: a compact neighbour centred in its own bay stands
126 px behind and 226 ahead of a standard bay's car at 45 degrees (73 behind and 130 ahead at 60), and its bay's back line limits how
far it can slide. The test stands each neighbour level with the car along the shared line (the straight row too), where it is nearest
the doors: that covers any position along the line and is stronger than a car parked in its bay, which may stand partly clear of the
door, so the controls bite and the doors still open. A level neighbour may stand partly outside its own bay.
Tests: `vehicle/bay_doors_open` (straight, 45 and 60 degrees).

## The ways and the finish

**P7. Aisle and driveway.** Each at least a van's width (125) and a margin, at least 150 px (the aisle by the lot's bay angle, P16: 170
straight, 160 at 45 degrees, 195 at 60; `driveway` 160). The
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

**P9. Keep clear.** Nothing solid (street lamp, clutter, podium, fence, lot lamp) stands in a lot's bays (an angled bay's parallelogram), aisle or driveway; no
lamp or clutter in a driveway's mouth (the driveway's width plus `mouth_margin`, across the whole sidewalk).
Tests: `worldgen/district_lots_clear`.

## The ground, the reads, the walkers

**P10. Ground.** A lot is asphalt floor (the street light layer, no sound surface, the district's tile grid) cut to at most
`tile_max` on a side, inside `district_bounds`, walkable on the baked nav map (a path from the driveway to each bay's centre;
only a fence and lot lamps carved) and lit by the street layer. A lot is not `sidewalk`, so no civilian starts in it, and
a calm civilian walks round its floor, and crosses it only with a lot on every straight way back, or when the edges the lots leave it are all sealed
(`docs/civilians.md` CV1, CV5): a walkway crosses a driveway on sidewalk, and a civilian placed deep in a block's sidewalk walks round the lot to the ring.
Tests: `worldgen/district_lots_ground`.

**P11. Reads.** `DistrictReads.get_bays(district)`: per bay `{ rect, center, facing, angle, corners, variant, kind "lot", block }`
(`angle` 90, 60 or 45; `corners` its four painted corners, `rect` their bounding box, `center` the parallelogram's centre where a
vehicle parks, `facing` along the painted angle toward the nose); `DistrictReads.get_lots(district)`: per lot `{ rect, aisle,
driveway, mouth, block, position, angle, structure, worn, lines, slants, fence, lamps, ... }` (`lots.md`), in world space; lot lamps are
apart from the street lamps.
Tests: `worldgen/district_lots` (the records against the pieces), `worldgen/district_lots_ground`.

**P12. Walkways and civilians.** The walkway graph and the civilians work with lots: a walkway that crosses a driveway stays on
the sidewalk, a calm civilian walks round a lot, and crosses one only with a lot on every straight way back, or when the edges the lots leave it are all sealed (a civilian placed
where the straight way to the ring crosses a lot goes to a ring edge the straight way reaches, and a bend round another never
takes it onto the floor: CV1, CV5; one put on a lot walks out of it), and the district stays within the perf budget. Where civilians are placed is no rule of lots.
Tests: `worldgen/district_walkways` (a walk over a driveway on sidewalk), the civilian tests (`ai/civilian/`; with angled lots, which
grow a block, `ai/civilian/civilian_match_start_seed_77` and `_seed_9`), the district perf tests (`tools/run_tests.sh --domain=perf`).

## Angled bays

**P13. Angle.** Per lot the seed draws one angle for all its bays, from a stream of its own (`[seed, "lot_angle", block]`) by
`WorldGenLotConfig.angle_weights`: **straight** (90 degrees to the aisle, nose-in) 2, **45** 1, **60** 1. It shifts no other draw, so a
straight lot is exactly as P2 to P8 describe, and positions a, b and c may each be angled. A seed reproduces the layout. Test switch
`worldgen.lot_angles` (`WorldGenLotConfig.angles`) forces every lot straight, for a test whose seeded world must stay as it was:
`navigation/bands_weld_the_floor_seed_1`, `_seed_7` and `_seed_23` (their angled lots break a check on the bands' weld, a bake
problem; #323 tracks the weld at these seeds), and `civilian_with_no_way_out_leaves_routes_to_others`,
`civilian_flees_a_shot_walking_out` and `civilian_walks_again_after_quiet` (the shared `Walk.SEED` world).
Tests: `worldgen/district_lots` (a sweep gives every position straight, 45 and 60; the same layout twice; the angle's draw shifts no
other: each lot as it is with angles off, a straight one the same in every field).

**P14. Shape.** An angled bay is the straight bay of its variant (`bay_sizes`, width W across x depth D along the car) turned to the
angle: a parallelogram whose sides run along the car's axis (perpendicular width W, side length D + W cot angle) and whose back and
mouth edges run along the aisle; along the aisle it takes W / sin angle. Its backs line up with the row's; a shallower bay's mouth stops
short of the aisle, as with straight bays. The block grows its column or row to fit the larger lot. A vehicle fits it as P5 and P6 say
of a straight bay (P5 and P6 hold unchanged at 45 and 60 degrees; `vehicle/bay_fit` and `vehicle/bay_doors_open` show it).
Tests: `worldgen/district_lots` (the corners are the turned bay: its width, its side length, backs and mouth along the aisle; big
enough for what it holds), `vehicle/bay_fit`, `vehicle/bay_doors_open`.

**P15. Lean.** Noses lean away from the driveway, so a car that comes in from it turns in forwards: in an `a` or `c` lot toward the far end
of the aisle, in a `b` lot (a row each side of an aisle running in from the street) both rows lean into the block, a herringbone. A
bay's `facing` is the unit vector along its painted angle toward its nose: its sides' direction, at the bay's angle to the aisle.
Tests: `worldgen/district_lots` (facing along the corners' sides at `angle` to the aisle, leaning away from the driveway).

**P16. Aisle for backing out.** The aisle by angle is 170 straight, 160 at 45 degrees and 195 at 60 (never under 150). A car backing
straight out of an angled bay's mouth along its own axis has at least a car's length (220) before the aisle's far edge, so aisle /
sin angle >= 220 (160 / sin 45 = 226, 195 / sin 60 = 225), a shallower bay having more. The lot is sized so that line, and every
bay's corners, lie inside its band.
Tests: `worldgen/district_lots_clear` (the line stays in the lot, off every bay and clear of anything solid, and ends in the aisle;
aisle widths).

**P17. Painted and reachable.** An angled bay is painted with a back line along the aisle (the lot's `lines`) and a slanted line along
each side, shared by neighbours and as long as the longer of the two (the lot's `slants`, `[from, to]` centre lines `line_width` wide,
in the frame of `lines`; each lot floor's `marks.bays.slants`); Objects lays them clipped to each floor tile, worn paint faded and
broken line by line from the lot's seed as the straight lines are. Fences, lot lamps, street lamps and clutter keep off each bay's
parallelogram, the aisle, the driveway and the mouth, and every angled bay is reachable from the driveway on the nav map.
Tests: `worldgen/district_lots` (each side has its slant, none through a bay), `worldgen/district_lots_paint` (the slants reach
each floor), `objects/street_bay_marks`, `worldgen/district_lots_clear`, `_finish`, `_reach`, `_ground`.
