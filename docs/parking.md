# Parking lots

Surface parking beside the towers of a district (#295): a lot is asphalt inside a block with painted **bays** of three
variants, straight or angled (#296), an **aisle** and a **driveway** across the sidewalk to the street, and a **finish** (open,
lamps or a low fence, fresh or worn paint). Along the roads, the seed picks curbside parking per road (#297: P13 to P22), and
every block without a lot has a **loading zone** at its front door's curb (#298: P28 to P35). A match may park cars and vans in
the lots' and curbs' bays, never in a loading zone (`docs/vehicles.md` V9). Rules P1 to P35, each enforced by the tests named under it
(`tools/run_tests.sh <id>`), following the convention of `docs/doors.md`. The code: `DistrictLots` and `DistrictLayout`
(`.claude/skills/domain-worldgen/lots.md`), `DistrictCurbs` and `DistrictLoading` (`curbs.md`, `loading.md`); tuning `WorldGenLotConfig`,
`WorldGenCurbConfig`. Terms: `GLOSSARY.md` (parking lot, bay, bay angle, bay variant, aisle, driveway, lot finish, parking
lane, curb bay, cut-in bay, kerb extension, driving width, door band, junction approach, loading zone, forced side, sidewalk
strip).

## Which blocks, where, how much room

**P1. Which blocks.** Per district the seed picks 2 or 3 of the nine blocks (the house's may be one), from RNG streams of
their own (`[seed, "lots"]`, per block `[seed, "lot", block]`, `[seed, "lot_angle", block]` and `[seed, "lot_finish", block]`),
so no other draw shifts. A seed reproduces its lots exactly. `WorldGenLotConfig.enabled` (test switch `worldgen.lots`) turns lots
off: a district is then built exactly as before. The worlds pinned to a layout run with lots off; a few pinned to straight lots
only run with `worldgen.lot_angles` off (P23).
Tests: `worldgen/district_lots` (2 or 3 lots over a sweep of seeds, one per block, the same twice),
`navigation/bake_matches_recorded_colliders`,
`ai/civilian/civilian_hides_in_a_tower`, `ai/civilian/civilian_flees_away_from_a_shot`,
`ai/civilian/civilian_match_start_seed_98`, `ai/civilian/civilian_never_runs_past_the_shooter`,
`ai/civilian/civilian_leaves_a_sealed_pocket`, `ai/civilian/civilian_turns_from_a_shot_ahead`,
`lighting/light_3d_dusk_and_sky` (the last eight run with lots off: their pinned places are those of a district without lots).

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
Tests: `vehicle/bay_fit` (bays laid from `WorldGenLotConfig` in an arena; also the angled rows at 45 and 60 degrees, P24).

**P6. Doors open beside neighbours.** With cars in both neighbouring bays, compact ones (the narrowest) standing against the lines they
share with the bay, a car in a standard bay boards by both front doors and a van in a large bay by its front-left door (V1,
`docs/vehicles.md`), each time opening only that door. The width is self-contained: no rule between neighbours' variants.
Controls: a neighbour 4 px nearer blocks the car's front-left, the car's front-right and the van's front-left door.
At 45 and 60 degrees (P24) the neighbours' bays are staggered along the cars' axis: a compact neighbour centred in its own bay stands
126 px behind and 226 ahead of a standard bay's car at 45 degrees (73 behind and 130 ahead at 60), and its bay's back line limits how
far it can slide. The test stands each neighbour level with the car along the shared line (the straight row too), where it is nearest
the doors: that covers any position along the line and is stronger than a car parked in its bay, which may stand partly clear of the
door, so the controls bite and the doors still open. A level neighbour may stand partly outside its own bay.
Tests: `vehicle/bay_doors_open` (straight, 45 and 60 degrees).

## The ways and the finish

**P7. Aisle and driveway.** Each at least a van's width (125) and a margin, at least 150 px (the aisle by the lot's bay angle, P26: 170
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

**P11. Reads.** `DistrictReads.get_bays(district)`: per lot bay `{ rect, center, facing, angle, corners, variant, kind "lot", block }`
(`angle` 90, 60 or 45; `corners` its four painted corners, `rect` their bounding box, `center` the parallelogram's centre where a
vehicle parks, `facing` along the painted angle toward the nose). The curb bays follow the lots' in the same read (P20).
`DistrictReads.get_lots(district)`: per lot `{ rect, aisle, driveway, mouth, block, position, angle, structure, worn, lines, slants,
fence, lamps, ... }` (`lots.md`), in world space; lot lamps are apart from the street lamps.
Tests: `worldgen/district_lots` (the records against the pieces), `worldgen/district_lots_ground`.

**P12. Walkways and civilians.** The walkway graph and the civilians work with lots: a walkway that crosses a driveway stays on
the sidewalk, a calm civilian walks round a lot, and crosses one only with a lot on every straight way back, or when the edges the lots leave it are all sealed (a civilian placed
where the straight way to the ring crosses a lot goes to a ring edge the straight way reaches, and a bend round another never
takes it onto the floor: CV1, CV5; one put on a lot walks out of it), and the district stays within the perf budget. Where civilians are placed is no rule of lots.
Tests: `worldgen/district_walkways` (a walk over a driveway on sidewalk), the civilian tests (`ai/civilian/`; with angled lots, which
grow a block, `ai/civilian/civilian_match_start_seed_77` and `_seed_9`), the district perf tests (`tools/run_tests.sh --domain=perf`).

## Curbside parking

**P13. A choice per road.** Each of the eight roads draws one option from a stream of its own (`[seed, "curb", axis, k]`), so no
other draw shifts and a seed reproduces every choice: **none** (the road with no parked side), **one** (a parking lane on one side),
**both** or **cut-in** (a kerb extension on one side with bays notched into it), by `WorldGenCurbConfig.weights` (none 0.35,
one 0.3, both 0.15, cut-in 0.2). An outer road (the first and last of its axis) has a sidewalk on its block's side only: it
never draws both and parks on that side. A sweep of seeds draws all four options. `WorldGenCurbConfig.enabled` (test switch
`worldgen.curbs`) turns it off: a district then has no parked side and every road its config width (P14; each pinned seed's
layout digests as recorded).
A world pinned to a layout the curbs would change runs with it off.
Tests: `worldgen/district_curbs` (the same choices twice, all four options in about their weights, outer roads, the pre-#297 layout
digests with curbs off, no other draw shifted, a road tile's mark key and glyphs as with curbs off).

**P14. Driving width.** Every road of a district, inner or outer, parked or not, has a driving width of 340 px, two lanes of 170:
each takes a car (110) or a van (125) with a margin, so traffic passes both ways. The roads leave a car and a van room, at low
speed (about 100 px/s), to make every left and right turn at every junction of the district, setting out in their own right-hand
lane and ending on the exit arm, touching no sidewalk or kerb extension and nothing solid, with the opposite lane's room theirs to
use. A road without parking has its config width (`WorldGenDistrictConfig.road_widths_across` / `_down`, 340 by default); one with
parking is built `driving_width` (340) across plus a parking `lane` (145) for each parked side. A lone house's street ring is no
district road and keeps its own width (`WorldGenStreetConfig`). The layout reports each built width in `roads`, and every block,
tower, lot and shell past a widened road moves by what it grew. The road tile is the driving lanes alone: its centre dash, lane
glyphs and `StreetMarks.lane_width` are the driving lanes', it is never cut across, and mark keys and glyph numbers come from the
plain layout, so they do not move. Prewarm paints every size the options can make.
Tests: `worldgen/district_curbs` (widths, growth, dash and glyphs in the driving lanes, pre-warmed sizes), `worldgen/district_road_width`,
`worldgen/district_wide_glyphs`, `art/prewarm_paints_shared_textures`, `vehicle/junction_turns` (one turn of each shape; until
#360 it drives a stand-in hull, as shipped vehicles still stop at the seams between street floors).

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
gaps. `DistrictReads.get_bays(district)` returns the curb bays after the lots' as `{ rect, center, facing, angle, corners, variant,
kind "curb", block, road }`, in world space: `block` is the block whose sidewalk the bay borders and `road` the road's index (0 to
3 the roads along y left to right, 4 to 7 those along x top to bottom). `angle` and `corners` read as a lot's bay's (P11): a curb
bay's lines are square to its curb, so `angle` is 90 (it parks parallel, which `kind` and `facing` say), and `corners` are its
rect's, the two on the curb first, then the road side's beside the second and beside the first.
Tests: `worldgen/district_curbs` (the records against the layout and the floors), `worldgen/district_curbs_paint` (the lines laid on the
lane and notch floors: along each bay's road side, across its ends, none in a gap); `objects/street_bay_marks` covers the lots' floors
only, the lines `StreetMarks` lays from `marks.bays`.

**P21. A vehicle takes a curb bay.** A real car parked in a compact and in a standard curb bay, and a real van in a large one, lies
inside the bay and not across into the driving lane, and boards by its kerb-side doors over the sidewalk.
Tests: `vehicle/curb_bay_fit` (in a district built for seed 135, whose bays give each of its cases).

**P22. Walkers and budget.** The district with parking stays within the perf budget and its civilians cross as before.
For curbs, #297 raised the civilians-stress window's p95 budget from the standard's 20.0 ms to 21.5: with curbs on the window
covered the opening's fight frames (contact then at 6.9 s against 24.3 s off; straight lots, P23). #344 raised that guard's
budgets again, to average 18.0 ms and p95 23.5 (`docs/checkpoints.md` CP24); its max keeps the standard. The district
alone and the same fight over 1200 frames cost the same with curbs on and off (#297's runs, `domain-testing` (`perf-district.md`)).
Tests: the district perf tests (`tools/run_tests.sh --domain=perf`), the civilian tests (`ai/civilian/`).

## Angled bays

**P23. Angle.** Per lot the seed draws one angle for all its bays, from a stream of its own (`[seed, "lot_angle", block]`) by
`WorldGenLotConfig.angle_weights`: **straight** (90 degrees to the aisle, nose-in) 2, **45** 1, **60** 1. It shifts no other draw, so a
straight lot is exactly as P2 to P8 describe, and positions a, b and c may each be angled. A seed reproduces the layout. Test switch
`worldgen.lot_angles` (`WorldGenLotConfig.angles`) forces every lot straight, for a test whose seeded world must stay as it was:
`perf/match_civilians_stress` (with angled lots and curbside parking together two
of its defenders freeze on the way to their ambush post and no shot opens the window, #328; no guard measures 100 civilians in an
angled district), and `civilian_with_no_way_out_leaves_routes_to_others`, `civilian_flees_a_shot_walking_out` and
`civilian_walks_again_after_quiet` (the shared `Walk.SEED` world, with curbs off too).
Tests: `worldgen/district_lots` (a sweep gives every position straight, 45 and 60; the same layout twice; the angle's draw shifts no
other: each lot as it is with angles off, a straight one the same in every field).

**P24. Shape.** An angled bay is the straight bay of its variant (`bay_sizes`, width W across x depth D along the car) turned to the
angle: a parallelogram whose sides run along the car's axis (perpendicular width W, side length D + W cot angle) and whose back and
mouth edges run along the aisle; along the aisle it takes W / sin angle. Its backs line up with the row's; a shallower bay's mouth stops
short of the aisle, as with straight bays. The block grows its column or row to fit the larger lot. A vehicle fits it as P5 and P6 say
of a straight bay (P5 and P6 hold unchanged at 45 and 60 degrees; `vehicle/bay_fit` and `vehicle/bay_doors_open` show it).
Tests: `worldgen/district_lots` (the corners are the turned bay: its width, its side length, backs and mouth along the aisle; big
enough for what it holds), `vehicle/bay_fit`, `vehicle/bay_doors_open`.

**P25. Lean.** Noses lean away from the driveway, so a car that comes in from it turns in forwards: in an `a` or `c` lot toward the far end
of the aisle, in a `b` lot (a row each side of an aisle running in from the street) both rows lean into the block, a herringbone. A
bay's `facing` is the unit vector along its painted angle toward its nose: its sides' direction, at the bay's angle to the aisle.
Tests: `worldgen/district_lots` (facing along the corners' sides at `angle` to the aisle, leaning away from the driveway).

**P26. Aisle for backing out.** The aisle by angle is 170 straight, 160 at 45 degrees and 195 at 60 (never under 150). A car backing
straight out of an angled bay's mouth along its own axis has at least a car's length (220) before the aisle's far edge, so aisle /
sin angle >= 220 (160 / sin 45 = 226, 195 / sin 60 = 225), a shallower bay having more. The lot is sized so that line, and every
bay's corners, lie inside its band.
Tests: `worldgen/district_lots_clear` (the line stays in the lot, off every bay and clear of anything solid, and ends in the aisle;
aisle widths).

**P27. Painted and reachable.** An angled bay is painted with a back line along the aisle (the lot's `lines`) and a slanted line along
each side, shared by neighbours and as long as the longer of the two (the lot's `slants`, `[from, to]` centre lines `line_width` wide,
in the frame of `lines`; each lot floor's `marks.bays.slants`); Objects lays them clipped to each floor tile, worn paint faded and
broken line by line from the lot's seed as the straight lines are. Fences, lot lamps, street lamps and clutter keep off each bay's
parallelogram, the aisle, the driveway and the mouth, and every angled bay is reachable from the driveway on the nav map.
Tests: `worldgen/district_lots` (each side has its slant, none through a bay), `worldgen/district_lots_paint` (the slants reach
each floor), `objects/street_bay_marks`, `worldgen/district_lots_clear`, `_finish`, `_reach`, `_ground`.

## Loading zones

**P28. Which blocks.** Every block without a parking lot, the house's included, has exactly one **loading zone**; a block with a
lot has none. Zones take no draw: a seed reproduces them, and no road's choice and no block's plan, turn, tower build or lot
design changes for them. `WorldGenCurbConfig.loading` (test switch `worldgen.loading`) is on by default; off, curbs are exactly
as P13 to P22 build them, and with curbs off there are no zones and the district is as it was before curbside parking. Tests
whose pinned places are those of a district without zones run with it off: `ai/civilian/civilian_keeps_to_walkways`,
`ai/civilian/civilian_match_start_seed_98`, `ai/entry/entry_lead_reads_the_floor`,
`navigation/plan_ring_answers_like_the_district`, `navigation/plan_ring_follows_a_rebake`, and the draws and widths of
`worldgen/district_curbs`.
Tests: `worldgen/district_loading` (over a sweep of seeds a lot or one zone per block, the same twice, no other draw shifted;
with loading off the layouts recorded before zones).

**P29. Where.** A zone is on the street its block's front door faces, in that road side's parking lane or in a notch. It stands
past the front door the way the lane's traffic drives, so a van reaches it after passing the door, as near the door's strip as
one fits; it stands before the door only when no zone fits past it.
Tests: `worldgen/district_loading`.

**P30. Size and room.** A zone is `loading_length` (320 px) along the curb by the lane (145) across, its `facing` along the curb the
way traffic drives. It keeps `margin` (20) off every tower's door strips (front and exits) across the lane, every crossing and
landing and every lot mouth. Unlike a bay (P17) it may reach into the junction approach, but it starts at least 100 px from
either end of its segment: the longer of the crossing (58) and the sidewalk's depth (80), along which the landing of the other
road's crossing runs, and `margin`. The front door always splits the curb a zone is sought along, even when its strip is tuned
too short to reach the lane. A block with no room on either side of its door grows its column or row along that street, 40 px
at a time, until a zone fits. A tower's podium in a zone's door band (P18) does not stop a zone.
Tests: `worldgen/district_loading` (clear of door strips, landings and mouths; zones in the junction approach and by a grown
block seen; a short front door strip).

**P31. A side parked for it.** Where the front door's side of the road parks nothing (the road drew no parking, or a lane or
cut-in on the other side), that side alone is parked, as a kerb extension the zone is notched into: a **forced side**. The other
side keeps its draw, so a road may have a lane on one side and an extension on the other; the road is built wider by the added
lane (P14), the choices themselves are as drawn, and the extension holds its curb bays like any cut-in's (P19). A zone is
reserved before its side's bays are laid: none comes within `margin` of it.
Tests: `worldgen/district_loading` (sides forced on a road with none and opposite a lane and a cut-in, lanes and cut-ins drawn
keeping their kind, the widths, no bay within `margin`).

**P32. Keep clear and reads.** No street lamp or sidewalk clutter stands in a zone or its door band (`door_band` past its kerb
side; `DistrictKeepouts.bays`). `DistrictReads.get_bays(district)` returns the zones after the curb bays, each as a curb bay's
record (P20) with `variant` and `kind` `loading` and `block` the block it serves.
Tests: `worldgen/district_loading` (the records of built districts; no lamp or clutter in a zone or its band).

**P33. Paint.** A zone is painted yellow on its floor: a line `line_width` wide inside each of its ends, across the lane, and one
inside its road side (none along its curb), and the word **LOADING** laid along the lane in the middle of the zone, reading along
its `facing`, its letters' feet to the curb, worn as a lane glyph is, with no arrow (`marks.zones`). A parked side's floor is cut
at `lane_tile_max` (720), so a zone may lie across two floors: each lays the part of a line on it, and the one holding most of
the zone lays the word whole, over its own end. With curbs and loading zones on the word is pre-warmed reading all four ways in
every detail variant.
Tests: `worldgen/district_loading_paint` (the yellow lines on the floors and their mesh, one word a zone inside them, upright to
the curb, no yellow elsewhere, none with loading off), `art/prewarm_paints_shared_textures`.

**P34. A van takes it.** A real van parked at a zone's centre along its `facing`, on a forced side and on a parking lane, on
roads running both ways, lies inside the painted lines and off the driving lane, and stays there.
Tests: `vehicle/loading_zone_fit`.

**P35. Sidewalk behind notches.** With loading zones on, the sidewalk along a block's side with notches (a zone's or bays') is a
**sidewalk strip**: floors of their own, so only they are cut at the notches' and kerb extensions' ends. A strip is a sidewalk
deep, stopping at a lot that reaches into it or lies less than 16 px past it, and is cut at `lane_tile_max`. In a district of
drawn plans (none forced) no sidewalk floor is thinner than 16 px. No curb lies between a sidewalk strip and more sidewalk
(P19). Street floors that meet share their side as built (one ends where the next begins, or no more than a 32-bit step past
it), so a point on the line between them lies on a floor.
Tests: `worldgen/district_loading` (the sidewalk floors of 150 seeds), `worldgen/district_floors_abut`.
