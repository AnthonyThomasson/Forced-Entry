# A district's security checkpoints (`DistrictCheckpoints`, `WorldGenCheckpointConfig`; interfaces 1 and 31)

The seed opens the ring of shells at `count` (0 to 8, default 3) of the eight ends of the four roads between blocks and lays
the ground of a checkpoint at each. The hardware (arms, gate, booth, barriers, fence, sign, tunnel roof and portal) is not
World Generation's: it is built from the records.

- **Places** draw from `[seed, "checkpoints"]` alone: a shuffle of the eight, the first `count` of it (so a higher count keeps a
  lower one's). `place` `2i + end`, `ROADS[i]` = 1, 2, 5, 6, `end` 0 the top or left. `count` 0 or `enabled` off (switch
  `worldgen.checkpoints`) is the district with its ring closed, node for node.
- **The own frame** (`record.frame` takes it to the world): origin on the outer street's edge at the middle of the road's driving
  lanes, -y out of the district, x to the right looking out; quarter turns, never mirrored. +x is the lane out (traffic keeps
  right).
- **The opening** (`left` / `right`, the wall faces): the built road (parking lanes too), a `sidewalk` each side, and
  `booth_room` on the `side` of the booth (`side` 1). The booth (`booth` footprint) stands `booth_gap` past the driving
  lanes, leaving an arm's motor post its place; the gate's opening is `gate_width` past the booth, at `gate_depth`. `line_y`
  (270) is on the city's side of the arms (290) and the gate; `mouth_y` 600; `end_y` `tunnel` (500) past the mouth.
- **Shells** (`open_ring`): the two beside an opening end at its wall faces and reach `back` past `end_y`; no other shell moves.
  A closed building of its own (`Checkpoint <place>`) stands between them and closes the tunnel, its near face at `end_y`.
- **Floors**: driving lanes (cut at `tile_max`, a floor edge at the crossing in front of the arms) and pavement either side out
  to the walls (cut at `lane_tile_max`; a parked side ends here as pavement). The stretch from the junction carries the arm's
  crossing and glyph and, at its far end, the crossing before the arms (`zebra_depth`). Their marks draw from keys of their own,
  and their crossings' landings join the keepouts. They are **not** in `get_district_street`, so not in `district_bounds`, the
  nav bake or a civilian's start.
- **Points** (world): cars `appear` / `disappear` (under the roof), `wait_in` / `wait_out` (at the arm, on the tunnel's side and
  the city's), `join` / `leave` (the outer street's lanes); people `appear` / `disappear`, `gate_in` (the tunnel's side of the
  gate) / `gate_out` (the city's), `join`. `link` `{ node, path }`: the walkway node nearest the gate and the way there from
  `gate_out`, over the outer road's crossing beside the opening. `DistrictWalkways` is unchanged.
- **Waiting cars** stand wholly in the checkpoint and short of the arm, both ways: the middle is `CAR_STOP` from `arm_y`, half
  of `LONGEST_VEHICLE` (260, a van) plus 25. That leaves a van's nose 9.5 px off what the arm sweeps: one that stops more than
  that long holds the arm up (#347, #350). Going out, a car stands on the crossing in front of the arms while it waits
  (accepted). What drives or walks here (#347, #348, #350) builds on this.
- **Lanes and vans** (for #350): a van (125 wide) does **not** fit the 100 px lane of a 200 px road past that arm's motor post,
  with only its own arm up; a car (110) does, by 1 px, and grazes it if it wanders. A van fits a parked road's lane (150) and
  any lane once every road drives 340 (#343), which the civilian traffic waits for (`worldgen/checkpoint_ways_through`).
- **Waiting walkers** (`gate_in` / `gate_out`) stand `GATE_CLEAR` (6 px) clear of what the gate sweeps
  (`CheckpointPartConfig.sweep_margin`, and on the tunnel's side the leaf's reach too), or it would never close.
- **Masks**: the sky mask and Vision's memory mask cover every street floor, so the checkpoints' floors make both a little
  coarser over the whole district (accepted).
- Reads and the record's fields: interface 31. Tests: `worldgen/checkpoint_places`, `_opening`, `_floors`, `_points`, `_waits_clear`, `navigation/checkpoint_no_route_past_street`.
