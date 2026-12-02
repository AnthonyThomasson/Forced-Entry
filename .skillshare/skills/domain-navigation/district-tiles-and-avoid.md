# Navigation: a district's tiles, planning ring and the avoid maps

Side file of `domain-navigation` (`SKILL.md`).

## A district's steering map: tiles (`nav_tiles.gd`)

`NavWorld.add` with `bounds` (a district's `root`, every tower's `rooms`, `WorldGen.district_bounds`) bakes the planning
region over the whole rect and the steering map as 512 px tile regions (`NavSteering_<column>_<row>`, children of the planning
region, `steering_regions(region)`). A tile is baked from its own walls, furniture and characters (`BORDER` 40 px past its edge, so neighbours meet) **only when those changed since its last bake**, so a character
stopping re-bakes one to four tiles: ~5 ms a tick, not ~57
(`steering_tiles_rebake_touched_test.gd`, `perf/bake_and_path_stress`). A lone house has one `NavSteering` region.

**Holes unchanged** (`NavSettle`): a tile's holes are unchanged when each outline matches the one it was baked from within `NavSettle.TOLERANCE`, 0.1 px, compared as shapes, so a piece settling by up to ~0.15 px after the build re-bakes no tile (exact: 40 of 49). a moved or tipped piece (D14) is due, and creep adds up against the baked holes. A shape leaning under `NavTwins.UPRIGHT_SLACK` (0.005 rad) is upright. Test: `steering_tile_settling_is_not_a_change_test.gd`.

- **The grid is on whole cells, and its borders agree and are welded** (`NavTiles.on_cells`, `nav_border.gd`, `nav_seams.gd`; `navigation/steering_seams_welded`, `seams_split_at_neighbour_vertices`, `tile_border_runs_match_a_cell_read`): the baker takes a rect to the nearest 4 px cell line, so `on_cells` grows the footprint to whole cells first. A cell is held by where its centre lies, so two tiles' columns along a border can differ; each tile is baked with its outermost column shut where it or the neighbour's cell across is held (`NavBorder.runs`). The server joins two polygons by an edge both hold (the same two cell corners), the rest only in its edge-connection pass (`steering-edge-connections.md`), so `NavSeams.weld` splits each tile's border edges at the vertices the neighbour has there (a polygon whose edge is cut is fanned into triangles: three collinear vertices make the server's queries wrong), after a bake lands (`NavTiles.rebake`, `land`), for the tiles that landed and their neighbours. The tile keeps its baked polygon (`NavSeams.RAW_META`) and holds a split copy, so a neighbour's re-bake splits from the baked one; a vertex a hair (1/128 px) off the border is put on it.
- **Walls are parsed tower by tower** and kept on the planning region (`NavTiles.walls_reaching`, or `walls_all` for every tower): a tile re-parses the towers reaching it,
  the planning re-bake takes every tower's from the cache and re-parses those near a moved piece. A wall shot up where nothing stands or
  moves waits for the next change there (a trade-off accepted for the district's speed; no test pins it).
- **Steering outlines are binned by grid range** (`NavTiles.bin`): an outline's bounds, grown by `BORDER` for the candidate
  range, select only the tile cells it can touch, then the original exact rectangle tests preserve border contact and outline
  order. Reaches that are not a steering-tile grid (the planning ring's one large footprint) keep the every-reach scan. Bounds
  are remembered by outline contents, so unchanged furniture is not measured again and a moved outline gets a fresh bound.
  Test: `navigation/steering_bins_match_full_scan`.
- **A district's steering tiles bake one a frame and land together** (`tick.md`): a tick with several tiles due starts their bakes a physics frame each, on worker threads (a moving walker's own first), and lands them in one frame `NavBakeConfig.tile_frames` after the last start, one steering-map sync.
- **A lone house's steering re-bake lands in its tick's frame** (`nav_updater.gd`; `steering_rebake_lands_in_its_tick_test.gd`; a district's
  tiles land as a burst, above): a held walker re-looks for a way round a body every `RECHECK` s and the map answers a frame after the
  re-bake, so a late one costs a whole `RECHECK`. A district's planning gather is not in the tick: it runs a step a physics frame after it (`NavGather`, `rebake.md`) and its
  bake is async; the planning region stays whole, swapped in as one.

## Avoid routes and their maps (`avoid_route`, `avoid_map`)

A walk that should keep out of some floor (the AI's doorway views, `docs/tactical-entry.md` E18, or bodies in the way) plans on a map with it
carved out. Callers outside Testing ask `avoid_route` (interface 9), which owns the sequence over the planning region
(`NavWorld.on(map).region`) and `avoid_map`; `body_hole` is the bake's own 10-sided circle (`NavHoles.CIRCLE_SEGMENTS`). The planning bake keeps its source on its region, so
the avoid bake is the same geometry plus the holes, fused and snapped. Each key gets a map of its own with one child region `NavAvoid`,
baked on a worker thread and landed `NavBake.frames_for` frames after its start (the ask, unless it waits its turn: `rebake.md`) (`NavBake`;
`ready(map)` is false until it answers). Asking again returns the same map and marks it asked; once the planning bake is redone it is baked
again in place, the old mesh answering meanwhile. A map nobody asked for in `avoid_idle_frames` (`GameClock` frames, 1200 = 20 s, so a run
frees the same maps on the same frame) is freed with its region by the next ask for another key on the same planning map (the sweep runs only
inside `avoid_map`), and every one is freed with its world. The domain's own maps (avoid, steering, ring) come from `NavMaps.make`;
`NavMaps.release` frees one and forgets its remembered routes and snaps (`released_maps_forget_caches`). Invalid when the region has no bake. Tests: `tests/navigation/avoid_map_*`,
`avoid_route_*`, `body_hole_rings_a_body`, `on_map_gone_fires_once`.

## The planning ring (`nav_ring.gd`)

The AI plans on the world's navigation map, and the server scans **every polygon** of a map to place a query's two ends (Godot 4.4 `_query_task_find_start_end_positions`, `map_iteration_get_closest_point_to_segment`: no culling by region box), so a district's map (~800 polygons) costs ten times what a lone house's (~130) does: a route 54 us against 11 us, a snap 15 us against 3.4 us, hundreds a decision. The match is fought in one building, so `NavWorld.add`, for a site with `bounds` and `focus` (the match building's rooms), adds `NavRing` (`NavRing.region_of`), a child region on a map of its own (`NavRing.map_of`): the building's rooms and an outdoor ring (`BOUNDS_PAD`, 160 px) round them, ~80 polygons, baked from the same walls and furniture holes as the district map (`NavRing.job`).

- **Only `snap`, `snap_within` and `route` look at it.** The AI is handed the district map as always; each query asks `NavRing.map_for(map, points)`: the ring map when every point lies `NavRing.MARGIN` (32 px, past the bake's edge erosion) inside the ring's rect and the ring answers, else the district's. A `route` whose ring path stops short of a goal that is on the floor (a way out round the ring's edge) is asked of the district map too, so no query goes unanswered (a goal off the floor keeps the ring's path, which ends where the district's does; a kept path may be longer than the district's when the shortest leaves the ring). `ready(map)` of the district map holds only once the ring is `ready`. Walking, steering, the avoid maps and the streets stay on the district's maps.
- **Re-baked with the planning map**, in one `NavRebake.swap` (a district tick's after its `NavGather`; `rebake_now`'s via `NavRebake.planning`): the planning map lands on the fixed frame `NavBakeConfig.district_frames` after the start and the ring on `ring_frames` (`rebake.md`); the planning bake's `done` waits for both. Each map is whole at any time.
- **A lone house has none** (`NavRing.region_of` null, `map_of` invalid; `map_for` returns the map): one planning map, no behaviour change.
- Tests: `plan_ring_answers_like_the_district` (same reachability and near length; outside the ring the district's answer), `plan_ring_follows_a_rebake`, `lone_house_has_one_planning_map`; the guard `perf/nav_plan_ring_stress`.
