9. **Main / Testing (through `MatchBuilder`) / AI → Navigation** (leaf: builds the maps)
   - **One world's nav is one node**, `NavWorld`; only its `add` bakes one.
	 `NavWorld.add(world, of_site) -> NavWorld`, a child of `world` (in the tree), bakes in the call (the planning region, the
	 steering map, a district's ring), then adds the holes overlay (hidden) and the re-baker. `of_site`: `{ root, rooms,
	 focus, bounds, agent_radius }`, the last three optional (`agent_radius`: `NavBuilder.AGENT_RADIUS`). The walkable area is the footprint of
	 `rooms` plus an outdoor ring, or the `bounds` rect (a district's streets, `WorldGen.district_bounds`; `root`
	 is then the district root, `rooms` every tower's, `focus` the match building's, for the ring), minus the plan footprints of `root`'s **wall
	 twins** (interface 29; doorways stay open, a lintel is no obstruction) **and each solid piece's twin** (walk-over decor has none). With no rooms nothing is baked.
	 - `start(wait := true)`, awaited: the re-baker's ticks start; with `wait`, first two physics frames, then until `settled()` (at most
	 `NAV_SYNC_MS`, then `push_error`); it ends if the nav is freed.
	 - `settled() -> bool`: **the one ready rule** for a world: its planning map (and ring) is `NavBuilder.ready`, and so is the
	 steering map, if any.
	 - `show_holes(on)`; `clear_of_furniture(point, margin) -> bool`: `point` keeps `margin` px from every `furniture_holes` hole of
	 `root` (read once a physics frame).
	 - `rebake_now(done := Callable(), steering_only := false) -> Array[NavBake]`: a re-bake now, moved or not, by the tick's path:
	 planning region and ring on a worker (`done` once landed), steering in the call. `steering_only`: no planning bake, `done` at once.
	 - Read-only: `region` (the planning `NavigationRegion3D`; null with none), `state` (`NavState`), `site` (`NavSite`: `house` = `root`, `rooms`, `agent_radius`, `bounds`, `focus`), `updater` (`nav_updater.gd`:
	 `enabled`, `timer`, `start()`, signal `rebaked`; for tests `busy()`, `ticking()`, `tiles_in_play()`), `overlay` (`nav_debug.gd`:
	 `furniture_holes()` / `character_holes()`, the polygons it draws, none until shown).
	 - `NavWorld.on(map) -> NavWorld`: the standing one whose planning region is on `map` (the newest if several share it; null with none, and for any other map);
	 `NavWorld.site_holding(region) -> NavSite`, `NavWorld.state_holding(region) -> NavState`.
	 - **State and teardown.** A world's maps (steering, ring, avoid), what each awaits and the snaps and routes learned are its `NavWorld.state` (`NavState`),
	 ended by one idempotent `NavWorld._teardown` (the planning region or the NavWorld leaves the tree), which tells `on_map_gone`. `NavState.of(map) -> NavState` and
	 `owner_of(map) -> NavWorld` find a map's world; a map no nav owns is answered uncached.
	 **All 3D** (ADR 0016): the region sits at `(root.x, 0, root.y)` on the navigation map of the twin
	 space's `World3D`: `NavWorld.map_of(node) -> RID`, `NavWorld.map_in(world: World2D) -> RID`. A plan point `(x, y)` is `(x, 0, y)`
	 (`NavPlan`): signatures here take plan `Vector2`s. Also published: `NavPlan.lift(p)`, `plan_of(v)`,
	 `plan_path(points)`, `closest(map, p)`, `path(map, from, to, optimize = true)` (the corridor `route` wraps).
	 **Doors are left out of every bake** (the group `doors`, interface 24), so paths cross a doorway and the walker opens it (ADR 0010). **A door standing at its open stop** has its leaf carved where it stands, if way stays open past it
	 (`domain-navigation`); `NavBuilder.leaf_in_map(door) -> bool` tells.
   - **Re-bake** is Navigation's own: `nav.updater` re-carves the furniture holes at the pieces' **current** positions, only when one has
	 moved, the planning bake on a worker thread landing on a fixed `GameClock` frame. `NavRebake.planning` and `swap`
	 return `Array[NavBake]` (`was_late`); the perf probe reads `NavBake.*_total`, `NavTiles.baked_total` / `threaded_total`, `NavBuilder.avoid_starts` / `avoid_rebakes`.
   - `NavBuilder.furniture_holes(house) -> Array` — the carved footprints (anchored pieces, open doors and leaning fallen ones, `NavLeaves.fallen_hole`, included) as world-space polygons: what
	 the overlay draws, the re-baker watches, `clear_of_furniture` keeps off and civilians walk round (23).
   - **Characters at rest are holes too, on a second map.** `NavBuilder.character_holes(parent) -> Array` (footprints of the living characters
	 at rest among `parent`'s children, none in group `UNCARVED`: civilians; bakes give `root.get_parent()`, so `add`'s `root` sits beside them), `NavBuilder.OBSTACLE_MARGIN` (px every carved footprint is grown by; the AI's entry geometry grows a body by it), `NavBuilder.steering_map(planning_map) -> RID` (a map of its own holding the furniture *and*
	 those holes; named when `add` returns, answering when `ready`; invalid with none and for any map but a planning one),
	 `steering_region(region)` and `steering_regions(region)` (one region for a lone house, 512 px tiles for a district). The AI plans on the furniture-only world map; its `Locomotion` puts a `NavigationAgent3D` on the steering map for a walk round a body at rest (`domain-ai` (`behavior-locomotion.md`)).
   - **Map queries**, what the AI asks of a baked map: `NavBuilder.ready(map) -> bool` (valid, synchronized, and has taken in
	 every region `add` put on it: a map still showing the previous navmesh is unbaked), `snap(map, p) -> Vector2` (`p` on the
	 navmesh; unchanged before the bake), `snap_within(map, p, rect, from) -> Vector2` (the same kept inside `rect`, a room, on floor a
	 route from `from` reaches, so never the far side of a thin wall nor a walled-off pocket), `route(map, from, to) -> PackedVector2Array` (the navigated waypoints; a straight segment before
	 the bake or with no path), `path_length(path) -> float`, `iterations(map) -> Array` (`[district, ring]` iteration ids, -1 without a ring: equal while neither took a re-bake in; the lead-walk memo keys on it). A repeat of an exact `(map, from, to)` `route` is answered from the world's bounded cache a re-bake starts afresh (`NavRoutes`). Use only these.
   - **A district's planning ring** (`NavRing`, a small map of the `focus` building): unknown to the AI. `snap`, `snap_within` and `route`
	 answer from it when they can; `ready(map)` waits for it. A lone house has none.
   - **Avoid routes**, for a walk that keeps out of some floor (doorway views, E18; bodies in the way):
	 `NavBuilder.avoid_route(map, carve, from, to, repeats = false) -> Dictionary` (`map`: the world's map; `carve`: `{ key: String,
	 holes: Array }`, closed world-space polygons, the same holes the same key; other entries are ignored): `{}` when
	 `map` has no planning region; `{ pending: true }` while the avoid map for `key` does not answer (asking starts its bake;
	 `repeats`: asked every beat while wanted, so a waiting bake no longer asked for drops); else `{ map, path, end_gap }`: the
	 avoid map, the route on it and how far (px) its end stops from `to` snapped onto the plain `map`. With no
	 server path the route is the straight `[from, to]`. The caller judges.
	 The avoid map is the planning bake plus the holes; `NavWorld.avoid_frames(map) -> int` frames till it lands; `avoid_frames_over(map)` those past the base count.
	 `NavBuilder.body_hole(pos, radius) -> PackedVector2Array`: a body's hole, a ring of `NavHoles.CIRCLE_SEGMENTS` corners `radius` px (margin included) round `pos`.
   - **A map's end:** `NavBuilder.on_map_gone(map, callable) -> bool` calls `callable` once, at the world's teardown; false, never
	 calling it, when no standing nav has `map` as its planning map. One callable given twice fires once.
   - **Testing only:** `NavBuilder.avoid_map(region, key, holes, repeats = false) -> RID` (over `NavWorld.on(map).region`): the step under `avoid_route`.

   `MatchBuilder.stage` (interface 23) makes one `add` and one `start` (`wait`: the spec's `wait_nav`). An NPC's `NavigationAgent3D` (`Locomotion`)
   pathfinds against the world's map. RVO is off: the re-baker re-carves shoved furniture, and the character's push physics bulldozes it in between.
   - Details: `domain-navigation` (`baker.md`, `rebake.md`, `tick.md`, `nav-state.md`, `district-tiles-and-avoid.md`).
