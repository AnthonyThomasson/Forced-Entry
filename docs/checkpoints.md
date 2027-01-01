# Security checkpoints

The district is closed in by a ring of solid buildings. The seed opens that ring at a few ends of the roads between blocks
and builds a **checkpoint** at each (#344): a way out of the district for civilians and their cars only. Checkpoints have no
guards. Rules CP1 to CP24, each enforced by the tests named under it (`tools/run_tests.sh <id>`). The code:
`DistrictCheckpoints` and `WorldGenCheckpointConfig` (`.claude/skills/domain-worldgen/checkpoints.md`), `objects/checkpoint/`
and `Passage` (`.claude/skills/architecture/interfaces/31-checkpoints.md`, which also has each checkpoint's record and its own
frame). Terms: `GLOSSARY.md` (checkpoint, fighter, passage, unseen line).

## Count and places

**CP1. How many.** 0 to 8, default 3 (`WorldGenCheckpointConfig.count`, a number past either end taken as that end). It is a
value in code, not a setup-window control.
Tests: `worldgen/checkpoint_places`.

**CP2. Where.** The places are the two ends of the four roads between blocks, eight in all. They are drawn from an RNG stream
of their own (`[seed, "checkpoints"]`), so no other draw shifts. A seed reproduces them, and a higher count keeps the places
of a lower one.
Tests: `worldgen/checkpoint_places`.

**CP3. None.** At a count of 0, or with the test switch `worldgen.checkpoints` off, the district is the one with its ring
closed, node for node. With checkpoints, only the shells beside the openings and the checkpoints' own ground differ. A lone
house has none.
Tests: `worldgen/checkpoint_places`, `worldgen/checkpoint_built` (none stands at 0 or switched off), and, with checkpoints
off, the district as recorded before them: `worldgen/district_curbs`, `worldgen/district_loading`,
`navigation/bake_matches_recorded_colliders`.

## The opening and the ground

**CP4. Width.** The opening is the road's width as built, parking lanes included, plus a sidewalk each side, plus room for the
booth on its side. It is read from the layout, so it follows any configured width.
Tests: `worldgen/checkpoint_opening` (plain, one-sided, two-sided and cut-in roads, and other configured widths).

**CP5. Shells.** The two shells beside an opening end at its sides and reach back past the tunnel's end. A closed building
stands between them and ends the tunnel. All stay closed and overlap nothing; no other shell changes.
Tests: `worldgen/checkpoint_opening`, `worldgen/checkpoint_floors` (the tunnel's end), `worldgen/district_layout`.

**CP6. Road and sidewalks.** A road in and out, the district's driving lanes carried on (340 px across, `docs/parking.md`
P14), and pavement either side to the walls, all the way to the tunnel's end. A road's parked sides end at the opening as
pavement. A crossing lies across the road at the junction and another just in front of the arms, which leads walkers from
the other sidewalk to the gate, with the lane glyph of the way in between the two. The district's own streets, their paint
and its bounds do not change, and no lamp or clutter stands on the walkers' way to a gate.
Tests: `worldgen/checkpoint_floors`, `worldgen/checkpoint_crossing_reaches_gate`, `worldgen/district_road_width` (the
lanes' width).

**CP7. The far end.** The road never ends in a void: it runs into a dark, roofed mouth. Past the ring's back the view shows
its plain backdrop, here as at the rest of the ring. The mouth is a concrete
portal 600 px past the outer street's edge, its posts at the opening's wall faces; the sun never lights the roof. The closed
end is 500 px further on, and the roof runs 100 px past it, as far back as the shells beside it.
Tests: `objects/checkpoint_tunnel_far_end`, `objects/checkpoint_tunnel_meshes`, `lighting/checkpoint_roof_unlit`,
`worldgen/checkpoint_floors` (floor to a closed end), `worldgen/checkpoint_opening` (the shells).

## The hardware

**CP8. What stands.** A barrier arm over each driving lane, both resting on a post between the lanes, 290 px past the street's
edge; a pedestrian gate on the booth's side; a booth; concrete jersey barriers and chain-link fence that close the other
sidewalk, both road edges and the gaps. Every still piece, the far end, sign and floodlights included, is built from the
checkpoint's record (`CheckpointFactory.spawn`). With the arms down and the gate shut, no walker gets through anywhere across
the opening.
Tests: `worldgen/checkpoint_built` (one checkpoint at each place, its arms over the lanes),
`worldgen/checkpoint_closes_opening`, `worldgen/checkpoint_opening` (the booth and gate on their side, the depths),
`objects/checkpoint_hardware_is_solid` (the posts).

**CP9. Ways stay clear.** No piece stands on a driving lane, in the gate's swing, or within a walker of a published point or
of the walkers' link. Open, the gate and lanes are clear: a civilian walks through the gate both ways, and a civilian's car
drives each lane with only that lane's arm up. The far end, sign and floodlights also stand off the arms' sweeps and the
booth, lie over none of the hardware and stay past the outer street. No car or van a match parks (`docs/vehicles.md` V9)
stands on a checkpoint's ground, on a published point or on the walkers' link.
Tests: `worldgen/checkpoint_closes_opening`, `worldgen/checkpoint_walk_through`, `worldgen/checkpoint_drive_through`,
`worldgen/checkpoint_drive_wide_roads`, `objects/checkpoint_tunnel_keeps_clear`, `objects/checkpoint_far_end_beside_hardware`,
`general/match_vehicles_keep_off_checkpoints`, `general/match_checkpoints_with_parked_vehicles` (the gate walked, the match's
vehicles in their bays).

**CP10. Indestructible.** Every solid piece, arms and gate included, stops rounds and never moves or breaks: not under shots, a
blast or a car. The booth, barriers and portal hide what is behind them; the chain-link and the thin posts of the sign,
column and floodlights are seen through. A vehicle meets a jersey barrier as a wall, its foot no ramp to it: it is not
climbed (`docs/vehicles.md` V13), and a crash into one is a crash. A straight run of barriers is one unbroken wall to a
vehicle, its joints no edge: a hull sliding along it goes as it would along one long barrier, and a crash into its side or
end is one crash.
Tests: `vehicle/checkpoint_barriers_are_not_climbed` (car and van, crashed and driven into them),
`vehicle/drives_along_a_barrier_run` (the joints, against one unbroken barrier; every row from every side; one crash),
`vehicle/pinned_against_a_barrier_row` (a character against a row),
`vehicle/checkpoint_wheels_read_the_floor` (no wheel stands on a barrier, a boom or the rest post),
`objects/checkpoint_hardware_is_solid` (the hardware at the arm, and the sign for the far end),
`objects/checkpoint_fighters_cannot_interact`, `objects/checkpoint_tunnel_far_end` (the portal; sight),
`objects/checkpoint_tunnel_keeps_clear` (the far end, sign and floodlights).

**CP11. Look and lights.** Worn municipal. Two red and white booms with counterweights lift upright; a steel mesh leaf swings
out, away from the city. The booth is lit, and each arm's motor post carries a signal lamp: red while the arm is down or
moving, green once it is up. Checkpoints share their meshes; the unseen line has none.
Tests: `objects/checkpoint_mesh`, `lighting/checkpoint_lights`.

**CP12. Sign and floodlights.** A "DISTRICT EXIT" sign and a hanging neon column stand by the arms, reading upright on all
four sides of the district, and "EXIT" with the place's number plus one is painted on the roof (place 0 reads EXIT 01). The
sign and column thin over a character under them; the tunnel never does. Two sodium floodlights hang over the sides of the
road, a stuttering tube over the mouth and a light on the sign: with the booth and the two arm lamps, seven lights a
checkpoint, all on in view with three checkpoints or eight. The floodlights, tube and sign light cast no shadow.
Tests: `objects/checkpoint_tunnel_meshes`, `objects/checkpoint_tunnel_fade`, `lighting/checkpoint_floodlights`,
`lighting/checkpoint_light_budget`.

## Motion and sound

**CP13. Open and close.** On a granted request an arm or the gate opens smoothly, an arm in 0.95 s and the gate in 0.9 s, and
on `request_close()` shuts in the same time. Nothing else shuts it. Each stage is posted on the `checkpoint` topic.
Tests: `objects/checkpoint_arms_and_gate_move`.

**CP14. Never on anyone.** An arm or the gate never closes on a living person or a vehicle. With one under it, it stays open;
one coming under it as it closes makes it reopen. It shuts once clear. A dead body holds nothing open.
Tests: `objects/checkpoint_never_closes_on_anyone`, `objects/checkpoint_never_closes_on_a_car_at_rest` (an empty car asleep,
`docs/vehicles.md` V11), `objects/checkpoint_never_closes_on_a_raised_car` (a car and a van up on a kerb, tilted on it
or on a dead body, `docs/vehicles.md` V13), `objects/checkpoint_civilian_leaves_the_match` (one taken out of the
match, `docs/civilians.md` CV18, holds nothing; one who joined passes).

**CP15. Sound.** Each motion has its own sound, at the arm or gate, as long as the motion. A part turned round in mid-motion
keeps one sound, as long as what is left. A refused request is silent. NPCs hear nothing of an arm or the gate.
Tests: `audio/checkpoint_sounds`, `audio/checkpoint_reversal_sound`, `ai/perception/checkpoint_is_unheard`.

## Who passes

**CP16. Requests.** A request names its requester. The gate opens only for a living civilian. An arm opens only for a vehicle
with a living civilian at the wheel (seated, not walking up or getting out) and no fighter aboard. Any other request is
refused and changes nothing.
Tests: `objects/checkpoint_grants_only_civilians` (the player, a defender and an invader, each on foot, driving and carried by
a civilian), `vehicle/checkpoint_line_claimed_seat` (walking up and getting out).

**CP17. Fighters cannot interact.** A fighter gets no prompt at an arm or the gate and cannot open, raise or break it by
Space, scroll, punch, kick, shot, blast or ramming. It is no door to the AI and nothing shoves it. A shut arm stops a car.
Tests: `objects/checkpoint_fighters_cannot_interact`.

**CP18. The unseen line.** Across the whole opening, on the city's side of the arms and gate, a line nobody sees stops
fighters and every vehicle an arm would refuse, an empty one included. It holds whatever the arms and gate are doing, so
nobody follows a civilian through. Civilians and civilian-driven cars pass. A barred vehicle driven into it stops without
a crash: no crash sound, no dent and nobody hurt. A walker is judged by the faction it has now: one that changes it is
stopped, or let through, from the next physics tick.
Tests: `character/checkpoint_line_stops_fighters`, `character/checkpoint_line_faction_change`,
`vehicle/checkpoint_line_stops_vehicles`, `vehicle/checkpoint_line_emptied_car`, `vehicle/checkpoint_line_car_at_rest`
(at rest, V11: shoved, shoved in the tick it is given a new 3D body, or left across the line),
`vehicle/checkpoint_line_stops_raised_vehicles` (at top speed off a kerb, over a body or a fallen door, shoved by a blast
and hopping, V13), `vehicle/checkpoint_line_over_sidewalks` (built checkpoints: over the sidewalks, along the walls and
slantwise past the barriers),
`general/match_checkpoints_with_parked_vehicles` (the player in a parked car and van), `worldgen/checkpoint_built` (wall
to wall), `worldgen/checkpoint_opening` (the city's side).

**CP19. Only legs and wheels.** Rounds, sight, grenades and small flying things (casings, chips, dropped items) cross the
line, and a corpse can lie across it.
Tests: `projectile/checkpoint_line_is_unseen`.

**CP20. No way past it.** No blast, knockback, door swing or car puts a fighter past the line. A car bearing a fighter onto it
stops as on a wall. A fighter cannot board a vehicle on the line or past it, and gets out on the city side, by another door
if need be, or stays seated. A vehicle already across the line when it stops being allowed drives on until clear.
Tests: `character/checkpoint_line_holds_against_shoves`, `character/checkpoint_line_holds_walking_fighters`,
`vehicle/checkpoint_line_holds_against_a_push` (a fighter's car shoved by a car and a van),
`vehicle/checkpoint_line_exit`, `vehicle/checkpoint_line_boarding`.

## Navigation and published points

**CP21. No route out.** The baked area still ends at the outer street. No NPC plans a route into a checkpoint, with a car
left stopped on the street before its opening (a hole in the map, `docs/vehicles.md` V10) or without.
Tests: `navigation/checkpoint_no_route_past_street`, `navigation/checkpoint_car_left_stopped`,
`worldgen/checkpoint_floors` (bounds unchanged).

**CP22. Published points.** Each checkpoint publishes these, each on a floor, cars keeping right:

| point | people | cars |
|---|---|---|
| `appear` / `disappear` | under the tunnel's roof | under the roof, in the lane in / the lane out |
| `gate_in` / `gate_out` | waiting at the gate, on the tunnel side / the city side | |
| `wait_in` | | waiting at the arm, on its tunnel side, in the lane in |
| `wait_out` | | waiting at the arm, on its city side, in the lane out |
| `join` | the walkway node the link reaches | where a car coming in joins the outer street |
| `leave` | | where a car going out leaves the outer street |

A link runs from `gate_out` over a painted crossing to the walkway node. The walkway graph itself is unchanged.
Tests: `worldgen/checkpoint_points`, `objects/checkpoint_tunnel_far_end` (under the roof).

**CP23. Waiting holds nothing open.** A walker at either gate point lets the gate shut, and a van at either wait point lets
both arms down, even stopped a few px past it.
Tests: `worldgen/checkpoint_waits_clear`.

## Budget

**CP24. Frame time.** The district performance guards stay in budget at the default count, but for
`perf/match_npc_vision`, red at times on its ms (`domain-testing` (`perf.md`)): on 31 Dec, before #345, it missed its p95 budget
of 23.0 ms in 1 of 5 plays with checkpoints and in 3 of 5 on main. One guard's budgets were raised for checkpoints, by
Anthony's decision on #344: `perf/match_civilians_stress`, average 16.7 to 18.0 ms and p95 21.5 to 23.5 ms (worst frame
33.4 as before; every other guard keeps its limits). 18.0 ms a frame is under 60 frames a second. Why: with checkpoints
on, its seed plays another fight (first contact at 8.3 s against 7.2), at about 163 M main-thread instructions a frame
against 139 M without them; over 5 `--quiet` plays a side after #345, medians of 16.90 ms avg and 22.46 p95 against 15.28
and 20.65. Measured before #345: checkpoints add about 2% over 14 fights, within chance, and about half of this fight's
extra cost is unexplained. Every number above was taken on the roads of before #343 (200 / 300 px). At 340 px, 6 `--quiet`
plays of `perf/match_civilians_stress` with checkpoints read 14.65 to 15.16 ms avg and 20.01 to 21.17 p95, contact at
8.2 s, about 153 M instructions a frame (not measured without checkpoints), and `perf/match_npc_vision` passed its one play
(p95 18.64 ms).
Tests: `perf/ambush_order_stress`, `perf/bake_and_path_stress`, `perf/cone_corner_cost`, `perf/frame_report_nav_counters`,
`perf/generate_houses_stress`, `perf/grenade_match_stress`, `perf/match_10v10_opening`, `perf/match_10v10_stress`,
`perf/match_5v5_stress`, `perf/match_civilians_come_and_go`, `perf/match_civilians_stress`, `perf/match_npc_vision`,
`perf/match_npc_vision_relative`,
`perf/nav_plan_ring_stress`, `perf/nav_rebake_lands_in_a_match`, `perf/nav_snap_repeat_stress`, `perf/render_3d_post_cost`.

## For traffic through a checkpoint (#347, #348, #350)

Reads: `DistrictReads.get_checkpoints` (records, `points`, `link`). No read gives a record's built node: find the
`Checkpoint` whose `record.place` matches. Nothing past the outer street is on the nav map or the walkway graph, so go from
point to point there.

**Cars (#347, #350).**
- `arm_in` is over the lane into the district, `arm_out` over the lane out; a car needs only its own lane's.
- Request the arm only once the driver is seated, and `request_close()` once through.
- Wait at `points.cars.wait_in` / `wait_out` (the car's middle). A van's nose there is 9.5 px short of what the arm sweeps, a
  car's 29.5 px: one that stops further on holds the arm up. Going out, a waiting car stands on the crossing in front of
  the arms.
- Every district lane is 170 px (`docs/parking.md` P14), so a car (110 px wide) and a van (125 px) each drive it clear of
  the posts. A road configured narrower than that still opens to its width: a 100 px lane leaves a car 1 px at the motor
  post, which it may graze, and does not fit a van.

**Walkers (#348).**
- `link.path` takes the outer road's crossing to node `link.node` (`points.people.join`). The walkway graph is not joined to
  it yet.
- Wait at `points.people.gate_in` / `gate_out`, both clear of the gate's swing. Request the gate with the walker, and
  `request_close()` once through.
- No NPC hears an arm or the gate.
