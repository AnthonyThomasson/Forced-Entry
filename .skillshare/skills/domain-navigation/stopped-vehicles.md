# Navigation: stopped vehicles are holes

Side file of `domain-navigation` (`SKILL.md`). Interfaces 9 and 19. Spec: `docs/vehicles.md` V10.

A vehicle (a child of the house's parent in the group `vehicles`) whose `still_for()` is at least `NavVehicles.stop_time` is a hole in
every map, as furniture is: `NavBuilder.solid_holes` is `furniture_holes`, then `NavVehicles.holes`, and every bake takes it (that order
everywhere: `NavSettle` compares holes in order). `NavVehicles.told` is the versioned read behind `NavWorld.stopped_vehicles`.

**Walls are chosen by the furniture alone**, so a vehicle stopping or leaving reads none (`NavSource.wall_reads` counts the reads):

- the updater keeps a vehicle baseline beside the furniture's, and the planning gather gets the furniture's own baseline when only a
  vehicle moved (`NavTiles._changed` reads every tower when the number of outlines changes);
- a tick on which only a vehicle moved bakes its steering tiles from the walls as last read (`NavTick.walls_due`,
  `NavTileBurst.begin(due, reread)`).

A character riding a vehicle leaves no hole of its own (`use.vehicle()`, duck-typed): a seated driver stands still by its own velocity.

Tests: `navigation/stopped_vehicle_is_carved`, `navigation/moving_vehicle_not_carved`, `navigation/vehicle_stop_rereads_no_walls`,
`ai/movement/npc_walks_round_a_parked_car`; reads shared by them: `tests/_navigation/vehicle_floor_probe.gd`.
