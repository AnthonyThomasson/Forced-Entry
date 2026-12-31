# Main: NPC placement

Side file of `domain-main` (`SKILL.md`).

## `match_spawner.gd`

`populate` builds one per match, over its `MatchHandle`, and records every NPC it places in `combatants` (spawn order).

- **Clear** (`is_clear`): at least `spawn_clearance` from every solid furniture footprint (`handle.nav.clear_of_furniture`,
  interface 9: read off shapes, right on the frame the house is built; it covers the parked vehicles) and twice that from every
  placed combatant. A room spot
  (`spawn_defenders`, `drop_in`) is the room's centre, then `SPAWN_TRIES` random points; nothing clear logs and falls back to the centre. A body spawned inside a piece is
  ejected with the piece's momentum and flung.
- **Invader team** (`spawn_invader_team`, `docs/leadership.md` LD27), one group packed round a point:
  - beside the front door (`_beside_front_door`): `DOOR_SIDE_OFFSET` along the outside wall from the doorway's centre, on a
    side drawn from `rng`, and `DOOR_OUT_OFFSET` out from the wall, clamped into the rooms' bounds grown by twice
    `invader_margin` less two `spawn_clearance`, so the first ring stays on the walkable ring round the house;
  - round a human invader (`around`, whose start every member keeps clear of);
  - no front door: `perimeter_point` of the bounds grown by `invader_margin`.

  `_group_spot` walks rings twice `spawn_clearance` apart (`GROUP_RINGS`) for the first spot that is clear, `_outdoors` and,
  beside the front door, outside the doorway's straight strip (`in_strip`); none logs and falls back to the point.
- **Vehicles move only whom they are in the way of** (`docs/vehicles.md` V9). Every spot is first chosen as if no vehicle
  stood anywhere. Only a displaced character (`displaced`) is chosen another, clear of the vehicles and of every
  vehicle-less spot, off a stream of its own (`aside_of`): a defender or a human defender in the same room, an invader
  round the same point, a civilian on another sidewalk point, a human stepping out of the front door
  (`MatchHuman.stepped_out`) at the nearest clear spot. The vehicle-less spot stays on the character (`BARE_SPOT`,
  `bare_spot`), and later draws are made against it. A civilian whose spot a moved fighter or human now stands on moves
  too.
- **`add_npc` goes through `MatchBuilder.enter`**, which places it, hands it the site, then adds it. A body added at the world origin and moved
  afterwards overlaps whatever stands there for a frame, and physics launches that piece across the map
  (`match_spawn_origin_test`).

## Civilians (`match_civilians.gd`, `MatchCivilians`: the handle's `crowd`)

A match's civilians (the spec's `civilians`: by default 100 in a district, none in a lone house; a named count in either) are
`ai/civilian/civilian.tscn`, recorded in `handle.crowd.civilians`, never among `combatants`, so `arm`,
`style`, the squads, HUD and verdict never see them. `populate` (interface 23) places, dresses and binds them; it takes the
spawner's clearance (`is_clear`), door strip (`front_door`, `in_strip`) and way in (`add`).

- **Where:** `_candidate` alone picks a point: a sidewalk floor drawn by area (`_sidewalks`: the district's, or
  the lone house's street ring; a hand-built house has neither, so none is placed), off every tower's or the house's body,
  its whole body on those floors (`_on_walks`: none starts partly over a kerb); a draw in the front door's straight strip,
  or not `is_clear` of furniture, combatants, the human, the `placed` and the civilians before it, or where the civilian controller's
  `shut_in(ground, at)` says one could not walk away, is drawn again (`CIVILIAN_TRIES`, then no more are placed).
- **Looks:** the styles of `MatchBuilder.styles_of(Factions.CIVILIAN)` (borrowed from the crews: `CharacterStyleConfig.borrowed_looks`), a
  look seed each, the plain `default_outfit`; the controller empties their hands. Spots and looks draw from `seed` XOR
  `CIVILIAN_SEED_SALT`, so combatants are placed, armed and styled alike with or without them.

- **Walk:** `populate` hands each the walking ground of the district or lone house (`CivilianGround.of`: the walkways, the parking
  lots' rects and street solids, the house's rect), a seed (`docs/civilians.md`) and the match's one hide-spots object.
  A test world's civilian actors come in as `placed` (count 0), their seeds drawn from the world's seed, no salt.

- **Mid-match** (`join` / `leave`, CV17, CV18): `join` runs the same `_place` (one spot, clear of where the combatants, the listed
  and the `placed` stand now; freed ones skipped; off the stopped vehicles by the spawner's rule, the spot apart drawn from
  the joiners' own `_aside` stream: a vehicle moves only whom it displaces then, and later joiners are usually, not always,
  the same) or `_stand` at the named point, vehicle or none, then `_dress` (borrowing a kept look) and
  `_bind`, with the ground as last read (read then, if never). It draws from the crowd's own stream, `seed` XOR
  `JOINER_SEED_SALT`, both `seed` and clearance as `populate` last got them. `_numbered` carries the names on. `leave` calls the
  controller's `let_go`, unlists, `queue_free`s and `WorldRng.forget`s; queued free only, so a crowd look already sorted this
  frame never misses a joiner.

Tests: `general/match_civilians_count`, `general/match_civilians_spawn`, `general/match_civilians_lone_house`,
`general/match_civilians_placed`, `general/match_civilians_same_start`, `general/match_civilian_joins`,
`general/match_civilians_come_and_go`, `general/match_civilian_joins_among_parked_vehicles`.
