# Navigation: stopped vehicles are holes

Side file of `domain-navigation` (`SKILL.md`). Interfaces 9 and 19. Spec: `docs/vehicles.md` V10.

A vehicle (a child of the house's parent in the group `vehicles`) whose `still_for()` is at least `NavVehicles.stop_time` is a hole in
every map, as furniture is: `NavBuilder.solid_holes` is `furniture_holes`, then `NavVehicles.holes`, and every bake takes it (that order
everywhere: `NavSettle` compares holes in order). `NavVehicles.told` is the versioned read behind `NavWorld.stopped_vehicles`.

**`told` is asked every physics frame** (each civilian asks), so it reads the outlines again only when they may have changed: a
vehicle joined or left, one is at work (its physics processing is on), has rested (`rested`) or left the tree since, one was not
listed (under way, not yet `stop_time`, no twin), or `stop_time` changed. `NavVehicles.reads` counts the reads. A new way for a vehicle's
footprint to change without its physics processing coming on needs its own signal here.

**In a district walls are chosen by the furniture alone**, so a vehicle stopping or leaving reads none (`NavSource.wall_reads` counts
the reads). A lone house has one parse of its walls, and any re-bake of its planning map reads it, a vehicle's too.

- the updater keeps a vehicle baseline beside the furniture's, and the planning gather gets the furniture's own baseline when only a
  vehicle moved (`NavTiles._changed` reads every tower when the number of outlines changes);
- a steering tile a vehicle alone left due is baked from the walls as last read, also on a tick where something else moved too:
  `NavTick` says `reread` false in its entry, and `NavTiles.parse_for` reads only the towers the other entries reach.

A character riding a vehicle leaves no hole of its own (`use.vehicle()`, duck-typed): a seated driver stands still by its own velocity.

Tests: `navigation/stopped_vehicle_is_carved`, `navigation/moving_vehicle_not_carved`, `navigation/vehicle_stop_rereads_no_walls`,
`navigation/resting_vehicles_are_not_read_again`,
`ai/movement/npc_walks_round_a_parked_car`; reads shared by them: `tests/_navigation/vehicle_floor_probe.gd`.
