9. **Main / Testing (through `MatchBuilder`) / AI → Navigation** (leaf: builds the map, the rest pathfind)
   - `NavBuilder.build(house, rooms, parent, agent_radius = NavBuilder.AGENT_RADIUS, bounds = Rect2()) -> NavigationRegion3D` — bakes one
	 region whose walkable area is the house footprint plus an outdoor ring (or, with a `bounds` rect, that rect: a district's streets out
	 to where its shells begin (they stand past it, off the map), `WorldGen.district_bounds`; `house` is then the district root and `rooms` every tower's), minus the plan footprints of the house's **wall twins** (interface 29; doorways stay open, a lintel is no obstruction) **and each
	 solid piece's twin** (anchored pieces too; walk-over decor has none).
	 **All 3D** (ADR 0016; `domain-navigation` (`baker.md`)): `NavigationServer3D`, 4 px cells; the region is a `NavigationRegion3D` at `(house.x, 0, house.y)` on the navigation map of the twin space's `World3D`: `NavWorld.map_of(node) -> RID`, `NavWorld.map_in(world: World2D) -> RID` (replacing `get_world_2d().navigation_map`). A plan point `(x, y)` is the floor's `(x, 0, y)` (`NavPlan`), so every signature here stays on plan `Vector2`s. Published, for `loco_agent.gd`, `agent_debug.gd`, tests: `NavPlan.lift(p) -> Vector3`, `plan_of(v)`, `plan_path(PackedVector3Array)`, `closest(map, p)`, `path(map, from, to, optimize = true)` (the corridor `route` wraps, what a `NavigationAgent3D` on the map walks), and `NavWorld`.
	 **Doors are left out of every bake** (the group `doors`, interface 24), so paths cross a doorway as if open and the walker opens the
	 door (ADR 0010). **A door at its open stop**, standing, has its leaf carved where it stands, if way stays open past it
	 (`domain-navigation`). `NavBuilder.leaf_in_map(door) -> bool` tells whether a door's leaf is in the map so (DR14).
   - **Re-bake** is Navigation's own: `nav_updater.gd` (built by `MatchBuilder.stage`) re-carves the furniture holes at
	 the pieces' **current** positions, only when a piece has moved, the planning bake on a worker thread, landing on a fixed frame (`NavBakeConfig`; a turn first when bakes pile up). The steering re-bake lands in the tick's frame in a house; a district's lands over frames, its planning one swapped in whole (`domain-navigation` (`rebake.md`, `tick.md`)).
	 `NavRebake.rebake` / `rebake_async` / `rebake_steering` are test-facing seams, not this surface: `rebake_async`,
	 `NavRebake.planning` and `swap` return `Array[NavBake]` (`was_late`); the perf probe reads `NavBake.*_total`, `NavTiles.baked_total` / `threaded_total`, `NavBuilder.avoid_starts` / `avoid_rebakes`. A bake lands on a `GameClock` frame.
   - `NavBuilder.furniture_holes(house) -> Array` — the carved footprints (anchored pieces, open doors and leaning fallen ones, `NavLeaves.fallen_hole`, included) as world-space polygons: what
	 `nav_debug.gd` draws, `nav_updater.gd` watches for a moved piece, `match_spawner.gd` keeps a spawn's clearance from and civilians walk round (23).
   - **Characters at rest are holes too, on a second map.** `NavBuilder.character_holes(root) -> Array` (footprints of the living characters
	 at rest under the region's parent, none in the group `UNCARVED`: civilians), `NavBuilder.OBSTACLE_MARGIN` (px every carved footprint is grown by; the AI's entry geometry grows
	 a body at rest by it to match the carve), `NavBuilder.steering_map(planning_map) -> RID` (a map of its own holding the furniture *and*
	 those holes; named from the frame `build` returns, before it has synchronized (`ready` tells when it answers); invalid with none),
	 `steering_region(region)` and `steering_regions(region)` (one region for a lone house, 512 px tiles for a district, re-baked by
	 `nav_updater.gd`). The world's own map stays furniture-only because the AI plans on it; the AI's `Locomotion` puts its
	 `NavigationAgent3D` on the steering map for a walk round a body at rest it knows of (`domain-ai` (`behavior-locomotion.md`)).
   - **Map queries**, what the AI asks of a baked map: `NavBuilder.ready(map) -> bool` (valid, synchronized at least once and has taken in
	 every region `build` put on it, so a map still showing the previous navmesh counts as unbaked), `snap(map, p) -> Vector2` (`p` on the
	 navmesh; unchanged before the bake), `snap_within(map, p, rect, from) -> Vector2` (the same kept inside `rect`, a room, on floor a
	 route from `from` reaches: `p` stepped toward its centre, then toward `from`, until its snap lands in it and is reached, so a point
	 by a thin wall never snaps to the far side, nor into a pocket furniture walls off; the entry's corners), `route(map, from, to) -> PackedVector2Array` (the navigated waypoints; a straight segment before
	 the bake or with no path), `path_length(path) -> float`, `iterations(map) -> Array` (`[district, ring]` iteration ids, -1 without a ring: equal while neither took a re-bake in; the lead-walk memo keys on it). A repeat of an exact `(map, from, to)` `route` is answered from a bounded cache a re-bake starts afresh (`NavRoutes`). Every user goes through these.
   - **A district's planning ring**: `NavBuilder.plan_ring(region, house, focus, agent_radius = NavBuilder.AGENT_RADIUS)`
	 (`MatchBuilder.stage`, for a district; `focus`: the match building's rooms) adds `NavRing`, a small map of that building.
	 **The AI does not know of it**: `snap`, `snap_within` and `route` take the world map as ever and answer from the ring when they
	 can, and `ready(map)` also waits for it. A lone house has none.
   - **Avoid routes**, for a walk that keeps out of some floor (doorway views, E18; bodies in the way):
	 `NavBuilder.avoid_route(map, carve, from, to, repeats = false) -> Dictionary` (`map`: the world's map; `carve`: `{ key: String,
	 holes: Array }`, closed world-space polygons and the set's name, the same holes the same key; other entries are ignored): `{}` when
	 `map` has no planning region; `{ pending: true }` while the avoid map for `key` does not answer (asking starts its bake;
	 `repeats`: asked every beat while wanted, so a waiting bake no longer asked for is dropped); else `{ map, path, end_gap }`: the
	 avoid map, the route on it and how far (px) its end stops from `to` snapped onto the plain `map`. With no
	 server path the route is the straight `[from, to]`, so `end_gap` is `to`'s own distance from its snap. The caller judges the gap.
	 The avoid map is the planning bake plus the holes, re-baked on the next ask for it after a planning re-bake (the old mesh answers meanwhile), and freed once nobody has asked for it for `avoid_idle_frames` (1200), by the next ask for another set on that same planning map, and with its world. `Locomotion` walks that map and `AgentDoorViews.walk_route` measures on it.
	 `NavBuilder.body_hole(pos, radius) -> PackedVector2Array`: the hole a body is carved as, a closed ring of
	 `NavHoles.CIRCLE_SEGMENTS` corners `radius` px (margin included) round `pos`.
   - **A map's end:** `NavBuilder.on_map_gone(map, callable) -> bool` calls `callable` once when `map`'s planning region leaves the
	 tree; false, never calling it, with no planning region. Connecting one callable to a map twice is an engine error.
   - **Testing only, the AI calls neither:** `NavBuilder.planning_region(planning_map) -> NavigationRegion3D` (null with none) and
	 `NavBuilder.avoid_map(region, key, holes, repeats = false) -> RID`, the steps under `avoid_route`.

   `MatchBuilder.stage` (interface 23) calls `build` once the house is built (then the overlay and the
   re-baker), then, with the spec's `wait_nav` (default on), waits until both maps are `ready`. A `NavigationAgent3D` (the NPC's, on its `NavAnchor`, kept at `(x, 0, y)` by `Locomotion`: `loco_agent.gd`) then pathfinds against the world's map (the AI sets `target_position` and steers at
   `get_next_path_position()`). RVO is off: shoved furniture is re-carved by the periodic re-bake, and in between (and for
   non-solid decor) a displaced piece is bulldozed by the character's push physics.
