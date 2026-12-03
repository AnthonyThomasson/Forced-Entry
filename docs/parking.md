# Parking lots

Surface parking beside the towers of a district (#295): a lot is asphalt inside a block with painted **bays** of three
variants, an **aisle** and a **driveway** across the sidewalk to the street, and a **finish** (open, lamps or a low fence,
fresh or worn paint). Along the roads, the seed picks curbside parking per road (#297: P13 to P22). Parked cars come later
(ambient cars); angled bays (#296) and loading zones (#298) are other tickets. Rules P1 to P22, each enforced by the tests
named under it (`tools/run_tests.sh <id>`), following the convention of `docs/doors.md`. The code: `DistrictLots` and
`DistrictLayout` (`.claude/skills/domain-worldgen/lots.md`), `DistrictCurbs` (`curbs.md`); tuning `WorldGenLotConfig`,
`WorldGenCurbConfig`. Terms: `GLOSSARY.md` (parking lot, bay, bay variant, aisle, driveway, lot finish, parking lane, curb
bay, cut-in bay, kerb extension, driving width, junction approach).

## Which blocks, where, how much room

**P1. Which blocks.** Per district the seed picks 2 or 3 of the nine blocks (the house's may be one), from RNG streams of
their own (`[seed, "lots"]`, per block `[seed, "lot", block]` and `[seed, "lot_finish", block]`), so no other draw shifts. A seed
reproduces its lots exactly. `WorldGenLotConfig.enabled` (test switch `worldgen.lots`) turns lots off: a district is then built
exactly as before. The worlds pinned to a layout run with lots off.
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

## Curbside parking

**P13. A choice per road.** Each of the eight roads draws one option from a stream of its own (`[seed, "curb", axis, k]`), so no
other draw shifts and a seed reproduces every choice: **none** (the road as it was), **one** (a parking lane on one side),
**both** or **cut-in** (a kerb extension on one side with bays notched into it), by `WorldGenCurbConfig.weights` (none 0.35,
one 0.3, both 0.15, cut-in 0.2). An outer road (the first and last of its axis) has a sidewalk on its block's side only: it
never draws both and parks on that side. A sweep of seeds draws all four options. `WorldGenCurbConfig.enabled` (test switch
`worldgen.curbs`) turns it off: a district is then built exactly as before (the layout of every pinned seed digests as it did).
The worlds pinned to a layout run with it off.
Tests: `worldgen/district_curbs` (the same choices twice, all four options in about their weights, outer roads, the pre-#297 layout
digests with curbs off, no other draw shifted, a road tile's mark key and glyphs as with curbs off).

**P14. Driving width.** A road with parking is built `driving_width` (300) across plus a parking `lane` (145) for each parked side;
each driving lane (150) takes a van (125) with a margin. A road without parking keeps its config width. The layout reports each
built width in `roads`, and every block, tower, lot and shell past a widened road moves by what it grew. The road tile is the
driving lanes alone: its centre dash, lane glyphs and `StreetMarks.lane_width` are the driving lanes', it is never cut across,
and mark keys and glyph numbers come from the plain layout, so they do not move. Prewarm paints every size the options can make.
Tests: `worldgen/district_curbs` (widths, growth, dash and glyphs in the driving lanes, pre-warmed sizes), `worldgen/district_road_width`,
`worldgen/district_wide_glyphs`, `art/prewarm_paints_shared_textures`.

**P15. The parked side's floors, crossings, landings.** A **parking lane** is asphalt (`curb_lane`) beside the road tile with a
gutter on its sidewalk side; a **kerb extension** (`cut_in`) is raised sidewalk (`kerb`) with a curb on its road side and at each
end by asphalt, the block's sidewalk dropping its curb where it lies against one. Where a lot's driveway meets a parked side the
side is plain asphalt across the driveway's mouth (no bay, no extension). The zebra runs kerb to kerb across the lane or
extension, and its landing grows from the outer edge, so the walkway's crossing stays inside it and civilians still cross. A
parked side's floor is cut at `lane_tile_max` (720) and a junction is one floor while parking is on.
Tests: `worldgen/district_curbs` (floors, curbs, mouths, crossings, landings, cuts), `worldgen/district_walkways` (crossings over a
lane and an extension, a zebra on every parked side at a junction end), `ai/civilian/civilian_crosses_by_a_crossing`,
`ai/civilian/civilian_passes_head_on_on_a_crossing`.

**P16. Curb bays.** A parked side holds **curb bays**, parallel to the curb in the three variants: compact 250 (a car, tight),
standard 280 (a car with room before and behind) and large 320 (a van) along the curb, 145 across (`bay_lengths`, `lane`). They
stand in **groups** of one to three side by side with a gap of 80 to 180 between two groups, from a stream of its own per road side
(`[seed, "curb_bays", axis, k, toward]`). The guarantee: a parked side (its three segments' free stretches together) whose stretches
can hold one bay of each variant, the three lengths shared out over them with each stretch's share side by side in one group
(250 + 280 + 320 = 850 px in one stretch), holds all three; `fill` keeps the room for the variants still wanted (a group runs on
past its drawn size, and a gap shrinks to its 80, when it must), and the rest are drawn by `variant_weights`. A side whose stretches
cannot hold all three has as many as fit, the first it lacks first, with no promise. Each bay lies wholly on parking-lane asphalt (a lane's floor or a notch's), and its `facing` is along the curb,
the way traffic drives in its lane (right-hand: the lane the lane glyphs lie in), so a vehicle parked in it has its kerb-side doors
toward the sidewalk.
Tests: `worldgen/district_curbs_clear` (variants, sizes, inside the lane or notch, groups of one to three and their gaps, `fill`
lays one of each variant, and over 80 seeds every side that can hold all three has them: the layout's `bay_sides`),
`worldgen/district_curbs_paint` (facing against the road's lane glyphs), `worldgen/district_curbs` (the bay's block and road).

**P17. Keep clear.** A bay keeps off every crossing and landing and off the **junction approach**: it starts at least the crossing
(58) plus `approach` (60) from its segment's junction end. It keeps off a lot driveway's mouth extended across the parking lane,
off the strip of any tower's door zone across its lane, and `margin` (20) clear of each.
Tests: `worldgen/district_curbs_clear` (crossings, landings, approach, mouths, the towers' own door zones).

**P18. The door band.** Each bay's **door band** is the bay's length by `door_band` (55) over the sidewalk past it: a car's kerb-side
door reaches 54.06 out, and the stand point of whoever steps out is within it. A bay whose door band would meet a tower's body
(the rooms grown by the podium band and margin: the podium is solid and stops the door) is not laid, so a parked vehicle's kerb-side
doors open over the sidewalk. The bays and their door bands are keepouts for the street lamps and the sidewalk clutter
(`DistrictKeepouts.bays`): lamps and clutter are drawn as before and none stands in a bay or its band, so they fall in the gaps
between groups.
Tests: `worldgen/district_curbs_clear` (no lamp or clutter in a bay or its band, no band meeting a podium piece or a tower's rooms).

**P19. Cut-in bays.** On a cut-in road the groups are **notches**: asphalt cut into the kerb extension, lane-deep, as long as the
group. The kerb extension stands between notches and at the segment's ends, with a curb on each end facing a notch; the block's
sidewalk behind a notch has a curb facing it (and none behind the extension, which is more sidewalk).
Tests: `worldgen/district_curbs` (notches are asphalt floors with paint, the sidewalk behind each has its curb, the extension past
each end has its curb, no curb behind an extension).

**P20. Paint and reads.** Each bay's lines are painted on its floor (`marks.bays`, the lots' shape, fresh paint): a line across
the lane at the end of each bay (not at a notch's outer ends, which curbs close) and one along the bay's road side; none in the
gaps. `DistrictReads.get_bays(district)` returns the curb bays after the lots' as `{ rect, center, facing, variant, kind "curb",
block, road }`, in world space: `block` is the block whose sidewalk the bay borders and `road` the road's index (0 to 3 the roads
along y left to right, 4 to 7 those along x top to bottom).
Tests: `worldgen/district_curbs` (the records against the layout and the floors), `worldgen/district_curbs_paint` (the lines laid on the
lane and notch floors: along each bay's road side, across its ends, none in a gap); `objects/street_bay_marks` covers the lots' floors
only, the lines `StreetMarks` lays from `marks.bays`.

**P21. A vehicle takes a curb bay.** A real car parked in a compact and in a standard curb bay, and a real van in a large one, lies
inside the bay and not across into the driving lane, and boards by its kerb-side doors over the sidewalk.
Tests: `vehicle/curb_bay_fit` (in a district built for a seed with parking).

**P22. Walkers and budget.** The district with parking stays within the perf budget and its civilians cross as before.
The civilians-stress window's p95 budget is 21.5 ms (the standard's 20.0 plus 1.5: with curbs on the window covers the
opening's fight frames, contact at 6.9 s against 24.3 s off); its avg and max keep the standard. The district alone and the
same fight over 1200 frames cost the same with curbs on and off (`match_civilians_stress`'s header).
Tests: the district perf tests (`tools/run_tests.sh --domain=perf`), the civilian tests (`ai/civilian/`).
